// SPDX-License-Identifier: AGPL-3.0-only
import Darwin
import Foundation

/// Exactly one subprocess owns each live session. It receives no persisted commands.
@MainActor
final class WorkerProcess {
    enum Event {
        case message(WorkerMessage)
        case invalidResponse
        case closed
        case terminated
    }

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let session = UUID().uuidString
    private let exited = DispatchSemaphore(value: 0)
    private let handle: (WorkerProcess, Event) -> Void
    private var lines = WorkerLines()
    private(set) var stopping = false

    init(pythonURL: URL, backendURL: URL, handle: @escaping (WorkerProcess, Event) -> Void) throws {
        self.handle = handle
        process.executableURL = pythonURL
        process.currentDirectoryURL = backendURL
        process.arguments = ["-B", "-E", "-s", "-u", "-m", "omarchy_veazy"]
        var environment = ProcessInfo.processInfo.environment
        environment["OMARCHY_VEAZY_WORKER_SESSION"] = session
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.standardError

        // Commands are small and serialized. Never queue a pending write to be
        // performed later on wake, a mode change, or a stale connection.
        let fd = input.fileHandleForWriting.fileDescriptor
        guard fcntl(fd, F_SETNOSIGPIPE, 1) != -1, fcntl(fd, F_SETFL, O_NONBLOCK) != -1 else {
            throw CocoaError(.fileWriteUnknown)
        }
        process.terminationHandler = { [weak self, exited] _ in
            exited.signal()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.handle(self, .terminated)
            }
        }
        try process.run()
        readNext()
    }

    // One bounded read in flight. Backpressure also applies while the UI is busy.
    private func readNext() {
        let file = output.fileHandleForReading
        DispatchQueue.global(qos: .utility).async { [weak self] in
            // A single pipe read returns whatever is available. FileHandle's
            // read(upToCount:) may wait for a full buffer on macOS.
            var bytes = [UInt8](repeating: 0, count: 4096)
            var count: Int
            repeat {
                count = Darwin.read(file.fileDescriptor, &bytes, 4096)
            } while count < 0 && errno == EINTR
            let data = count > 0 ? Data(bytes.prefix(count)) : Data()
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.stopping else { return }
                guard !data.isEmpty else {
                    self.handle(self, .closed)
                    return
                }
                do {
                    let messages = try self.lines.receive(data, session: self.session)
                    for message in messages where !self.stopping {
                        self.handle(self, .message(message))
                    }
                    if !self.stopping { self.readNext() }
                } catch {
                    self.handle(self, .invalidResponse)
                }
            }
        }
    }

    func send(_ command: String, args: [String: Any], id: String) throws {
        var request = try JSONSerialization.data(withJSONObject: [
            "version": 1, "id": id, "command": command, "args": args
        ])
        request.append(10)
        guard !stopping, process.isRunning, request.count <= 4096 else { throw InvalidMessage() }
        try input.fileHandleForWriting.write(contentsOf: request)
    }

    func stop() {
        guard !stopping else { return }
        stopping = true
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.forceStop() }
    }

    private func forceStop() {
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }

    // Only application shutdown waits. The termination handler signals on a
    // background queue, so this also works as the main run loop is torn down.
    func stopAndWait() {
        stop()
        if process.isRunning, exited.wait(timeout: .now() + 2) == .timedOut {
            forceStop()
            _ = exited.wait(timeout: .now() + 0.3)
        }
    }
}
