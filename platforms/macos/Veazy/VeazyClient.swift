// SPDX-License-Identifier: AGPL-3.0-only
import AppKit
import Combine
import Foundation

/// Shared by the menu bar and the panel. Only explicit user actions send requests.
@MainActor
final class VeazyClient: ObservableObject {
    @Published private(set) var demo = true
    @Published private(set) var state = "ready"
    @Published private(set) var snapshot: VeazySnapshot = .demo
    @Published private(set) var devices: [VeazyDevice] = []
    @Published private(set) var searched = false
    @Published private(set) var busy = false
    @Published private(set) var errorCode: String?
    @Published private(set) var errorMessage: String?

    private struct Request {
        let id = UUID().uuidString
        let sent = ContinuousClock.now
        let command: String
        let heaterOff: Bool
    }
    @Published private var request: Request? {
        didSet { scheduleTimeout() }
    }
    private let pythonURL: URL
    private let backendURL: URL
    private var worker: WorkerProcess?
    private var statusDeadline: ContinuousClock.Instant? {
        didSet { scheduleTimeout() }
    }
    private var watchdog: Task<Void, Never>?
    private var heating: Task<Void, Never>?
    private var observations: [NSObjectProtocol] = []
    private var uncertainOffUsed = false
    private var uncertain = false
    private var stopped = false
    private var awaitingStart = false

    var pending: Bool { request != nil }

    var fresh: Bool {
        guard !stopped, state == "ready", !snapshot.stale, !uncertain else { return false }
        return demo || (statusDeadline.map { $0 > .now } ?? false)
    }

    var canControl: Bool {
        fresh && snapshot.applicationValid == true && !busy && !pending &&
            snapshot.pendingCommand == nil && snapshot.confirmation != "pending"
    }

    var canSetHeaterOff: Bool {
        !stopped && state == "ready" && !busy && !pending && !uncertainOffUsed &&
            snapshot.applicationValid == true && snapshot.pendingCommand == nil
    }

    var canScan: Bool {
        !stopped && !demo && !busy && !pending && !awaitingStart &&
            worker?.stopping != true && (state == "disconnected" || state == "error")
    }

    var canDisconnect: Bool {
        !stopped && !demo && worker?.stopping == false && state != "disconnected" &&
            state != "disconnecting" && request?.command != "disconnect"
    }

    init(
        pythonURL: URL = URL.applicationSupportDirectory.appending(path: "Veazy/venv/bin/python"),
        backendURL: URL = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appending(path: "backend")
    ) {
        self.pythonURL = pythonURL
        self.backendURL = backendURL
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification] {
            observations.append(center.addObserver(forName: event, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.endSessionForSleep() }
            })
        }
    }

    func clearError() {
        errorCode = nil
        errorMessage = nil
    }

    private func fail(_ code: String, _ detail: String) {
        errorCode = code
        errorMessage = detail
    }

    func setDemo(_ value: Bool) {
        guard !stopped, demo != value else { return }
        resetSession()
        clearError()
        demo = value
        if value {
            worker?.stop()
            snapshot = .demo
            state = "ready"
        } else if worker != nil {
            // A fast Demo → Bluetooth switch waits for the old process to exit.
            awaitingStart = true
            busy = true
        } else {
            startWorker()
        }
    }

    func scan() {
        guard canScan else { return }
        if worker == nil { startWorker() }
        guard worker != nil else { return }
        devices = []
        searched = false
        send("scan")
    }

    func connect(_ id: String) {
        guard canScan, devices.contains(where: { $0.id == id }) else { return }
        uncertainOffUsed = false
        uncertain = false
        snapshot = VeazySnapshot()
        statusDeadline = nil
        send("connect", ["device_id": id])
    }

    func disconnect() {
        guard canDisconnect else { return }
        state = "disconnecting"
        snapshot = VeazySnapshot()
        statusDeadline = nil
        send("disconnect")
    }

    func setTarget(_ value: Int) {
        guard canControl else { return }
        guard (40...210).contains(value) else {
            return fail("invalid_request", "Target must be between 40 and 210 °C.")
        }
        var next = snapshot
        next.targetTemperatureC = Double(value)
        changeTarget(next, command: "set_target", args: ["value": value])
    }

    func setOffset(_ kind: String, _ value: Int) {
        guard canControl else { return }
        guard ["boost", "superboost"].contains(kind), (1...99).contains(value) else {
            return fail("invalid_request", "Invalid boost offset.")
        }
        var next = snapshot
        if kind == "boost" { next.boostOffsetC = value } else { next.superboostOffsetC = value }
        changeTarget(next, command: "set_offset", args: ["kind": kind, "value": value])
    }

    func setHeaterMode(_ mode: Int) {
        guard mode == 0 ? canSetHeaterOff : canControl else { return }
        guard (0...3).contains(mode) else { return fail("invalid_request", "Invalid heater mode.") }
        if mode == 0 && !fresh { uncertainOffUsed = true }
        var next = snapshot
        next.heaterMode = mode
        changeTarget(next, command: "set_heater_mode", args: ["mode": mode], heaterOff: mode == 0)
    }

    private func changeTarget(_ next: VeazySnapshot, command: String, args: [String: Any],
                              heaterOff: Bool = false) {
        if !heaterOff {
            guard snapshot.heaterMode != nil, let target = next.proposedTarget else {
                return fail("unknown_status", "A confirmed heater mode and target are required.")
            }
            guard target <= 210 else {
                return fail("effective_limit", "Effective target above 210 °C is blocked.")
            }
        }
        guard demo else { return send(command, args, heaterOff: heaterOff) }
        clearError()
        var simulated = next
        simulated.effectiveTargetTemperatureC = next.proposedTarget
        if next.heaterMode != snapshot.heaterMode ||
            simulated.effectiveTargetTemperatureC != snapshot.effectiveTargetTemperatureC {
            heating?.cancel()
            simulated.setpointReached = false
            if simulated.heaterMode != 0 {
                heating = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    guard let self, self.demo, !Task.isCancelled else { return }
                    self.snapshot.setpointReached = true
                }
            }
        }
        snapshot = simulated
    }

    func setSetting(_ name: String, _ value: Bool) {
        guard canControl else { return }
        let key: WritableKeyPath<VeazySnapshot, Bool?>
        switch name {
        case "vibration": key = \.vibration
        case "charge_current_optimization": key = \.chargeCurrentOptimization
        case "charge_voltage_limit": key = \.chargeVoltageLimit
        case "boost_visualization": key = \.boostVisualization
        case "boost_timeout_disabled": key = \.boostTimeoutDisabled
        case "permanent_bluetooth": key = \.permanentBluetooth
        default: return fail("invalid_request", "Unsupported setting.")
        }
        guard snapshot[keyPath: key] != nil else { return }
        clearError()
        if demo {
            snapshot[keyPath: key] = value
        } else {
            send("set_setting", ["name": name, "value": value])
        }
    }

    func setBrightness(_ value: Int) {
        guard canControl, snapshot.brightness != nil else { return }
        guard (1...9).contains(value) else { return fail("invalid_request", "Invalid brightness.") }
        clearError()
        if demo { snapshot.brightness = value }
        else { send("set_setting", ["name": "brightness", "value": value]) }
    }

    func diagnose() {
        guard canControl else { return }
        guard demo else { return send("diagnose") }
        clearError()
        snapshot.analysisCode = 0
        snapshot.analysisCategory = 0
    }

    func findDevice() {
        guard canControl else { return }
        guard demo else { return send("find_device") }
        fail("unconfirmed", "Simulated find request. No device was contacted.")
    }

    private func startWorker() {
        guard !demo, !stopped, worker == nil else { return }
        awaitingStart = false
        busy = false
        guard FileManager.default.isExecutableFile(atPath: pythonURL.path) else {
            state = "error"
            return fail("missing_dependency", "Veazy Python environment is missing.")
        }
        do {
            worker = try WorkerProcess(pythonURL: pythonURL, backendURL: backendURL) {
                [weak self] source, event in
                self?.receive(event, from: source)
            }
        } catch {
            abort("backend_stopped", "Unable to start the Veazy backend.")
        }
    }

    private func send(_ command: String, _ args: [String: Any] = [:], heaterOff: Bool = false) {
        guard !demo, !stopped, !pending || command == "disconnect",
              let worker, !worker.stopping else { return }
        clearError()
        let next = Request(command: command, heaterOff: heaterOff)
        do {
            try worker.send(command, args: args, id: next.id)
            request = next
        } catch {
            abort("backend_stopped", "Backend unavailable. The command will not be repeated.")
        }
    }

    private func receive(_ event: WorkerProcess.Event, from source: WorkerProcess) {
        guard worker === source, !stopped else { return }
        if case .terminated = event {
            worker = nil
            if awaitingStart { startWorker() }
            else if !source.stopping { abort("backend_stopped", "The Veazy backend exited.") }
            else { busy = false }
            return
        }
        guard !demo, !source.stopping else { return }
        switch event {
        case .message(let message): receive(message)
        case .invalidResponse: abort("invalid_response", "Invalid backend response.")
        case .closed: abort("backend_stopped", "The Veazy backend closed its response stream.")
        case .terminated: break
        }
    }

    private func receive(_ message: WorkerMessage) {
        switch message {
        case let .state(value, active):
            if request?.command == "disconnect" && !["disconnecting", "disconnected"].contains(value) {
                return
            }
            busy = active
            state = value
            if value != "ready" {
                snapshot = VeazySnapshot()
                statusDeadline = nil
            }
        case .snapshot(var data):
            guard state == "ready" else { return }
            // Only a new explicit connection can restore certainty, even if a
            // late notification contains the expected value.
            uncertain = uncertain || data.sessionUncertain
            data.sessionUncertain = uncertain
            if uncertain && request?.heaterOff == true { uncertainOffUsed = true }
            guard !data.stale, !uncertain, let age = data.statusAgeMs, age <= 2000 else {
                snapshot = data.expired
                statusDeadline = nil
                return
            }
            // A short status gap can recover before an actual timeout. A
            // successful off in that gap must not disable later off actions.
            if data.confirmation == "confirmed" { uncertainOffUsed = false }
            statusDeadline = .now + .milliseconds(2500 - age)
            snapshot = data
        case .devices(let results):
            if request?.command == "scan" {
                devices = results
                searched = true
            }
        case .error(let error):
            fail(error.code, error.message)
        case let .reply(id, failure, confirmation):
            guard id == request?.id else { return }
            request = nil
            if let error = failure { fail(error.code, error.message) }
            else if confirmation == "unknown" {
                fail("unconfirmed", "The outcome of this command is unconfirmed.")
            }
        }
    }

    // Keep the menu bar accurate while the panel is closed. No polling timer
    // runs in demo or while the worker is disconnected and idle.
    private func scheduleTimeout() {
        watchdog?.cancel()
        let responseDeadline = request.map { $0.sent + .seconds(45) }
        let deadlines = [statusDeadline, responseDeadline].compactMap { $0 }
        guard let deadline = deadlines.min() else { return }
        watchdog = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard let self, !Task.isCancelled else { return }
            if deadline == responseDeadline {
                self.abort("request_timeout", "Backend timed out. The command will not be repeated.")
            } else {
                self.snapshot = self.snapshot.expired
                self.statusDeadline = nil
            }
        }
    }

    private func abort(_ code: String, _ detail: String) {
        worker?.stop()
        resetSession()
        state = "error"
        fail(code, detail)
    }

    private func resetSession() {
        heating?.cancel()
        heating = nil
        statusDeadline = nil
        request = nil
        busy = false
        awaitingStart = false
        devices = []
        searched = false
        state = "disconnected"
        uncertainOffUsed = false
        uncertain = false
        snapshot = VeazySnapshot()
    }

    private func endSessionForSleep() {
        guard !demo, !stopped else { return }
        worker?.stop()
        resetSession()
        fail("session_ended", "Bluetooth session ended after sleep. Connect again to read status.")
    }

    func shutdown() {
        guard !stopped else { return }
        stopped = true
        for observation in observations { NSWorkspace.shared.notificationCenter.removeObserver(observation) }
        observations.removeAll()
        resetSession()
        worker?.stopAndWait()
        worker = nil
    }
}
