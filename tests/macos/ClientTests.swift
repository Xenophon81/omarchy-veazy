// SPDX-License-Identifier: AGPL-3.0-only
// No UI, Bluetooth or external test library. Run via scripts/check-macos-client.
import AppKit
import Foundation

@main @MainActor
struct ClientTests {
    static let python = URL(fileURLWithPath: CommandLine.arguments[1])
    static let backend = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    static let client = VeazyClient(pythonURL: python, backendURL: backend)
    static var checks = 0

    struct Failure: Error {
        let name: String
    }

    static func check(_ name: String, _ condition: Bool) throws {
        guard condition else { throw Failure(name: name) }
        checks += 1
        print("PASS \(name)")
    }

    static func wait(_ name: String, until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try check(name, condition())
    }

    static func lines(_ name: String) -> [String] {
        let log = try? String(contentsOf: backend.appendingPathComponent(name), encoding: .utf8)
        return log?.components(separatedBy: "\n").filter { !$0.isEmpty } ?? []
    }

    static func fault(_ name: String = "") throws {
        try name.write(to: backend.appendingPathComponent("fault"), atomically: true, encoding: .utf8)
    }

    static func idleWorker() async throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        var disconnected = false
        var unknown = false
        var reply = false
        let worker = try WorkerProcess(pythonURL: python, backendURL: url) { _, event in
            switch event {
            case .message(.state("disconnected", false)): disconnected = true
            case .message(.snapshot(let data)): unknown = data.stale && data.heaterMode == nil
            case .message(.reply("idle", nil, _)): reply = true
            default: break
            }
        }
        defer { worker.stopAndWait() }
        try worker.send("status", args: [:], id: "idle")
        try await wait("Swift status exchange with unmodified idle Python worker") {
            disconnected && unknown && reply
        }
    }

    static func decoder() throws {
        var lines = WorkerLines()
        let valid = #"{"version":1,"session":"a","event":"state","data":{"state":"ready","busy":false}}"#
        let chunk = Data((valid + "\n" + valid + "\n").utf8)
        let first = try lines.receive(chunk.prefix(8), session: "a")
        let second = try lines.receive(Data(chunk.dropFirst(8)), session: "a")
        try check("partial and multiple JSONL messages", first.isEmpty && second.count == 2)
        for (field, invalid) in [("false", "0"), ("ready", "invented"), ("1", "2")] {
            let data = Data(valid.replacingOccurrences(of: field, with: invalid).utf8)
            let decoded = try? WorkerMessage.decode(data, session: "a")
            try check("reject invalid JSONL field \(field)", decoded == nil)
        }
    }

    static func demo() throws {
        try check("startup in demo with simulated telemetry", client.demo && client.fresh &&
                  client.snapshot.heaterMode == 0 && client.snapshot.batteryPercent != nil)
        try check("demo does not fabricate a measurement", client.snapshot.currentTemperatureC == nil)
        client.setTarget(40)
        client.setTarget(39)
        try check("minimum target and no implicit heating", client.snapshot.targetTemperatureC == 40 &&
                  client.snapshot.heaterMode == 0)
        client.setTarget(210)
        client.setTarget(211)
        client.setHeaterMode(2)
        try check("maximum target and unsafe boost blocked", client.snapshot.targetTemperatureC == 210 &&
                  client.snapshot.heaterMode == 0)
        client.setTarget(185)
        client.setHeaterMode(3)
        try check("superboost uses its own offset", client.snapshot.heaterMode == 3 &&
                  client.snapshot.effectiveTargetTemperatureC == 210)
        client.setTarget(186)
        client.setOffset("superboost", 26)
        try check("active superboost caps target and offset edits", client.snapshot.targetTemperatureC == 185 &&
                  client.snapshot.superboostOffsetC == 25)
        client.setHeaterMode(0)
        client.setBrightness(5)
        client.setBrightness(10)
        try check("demo brightness validated", client.snapshot.brightness == 5)
        client.clearError()
        try check("demo never spawned a worker", lines("sessions").isEmpty)

        let missing = VeazyClient(pythonURL: backend.appendingPathComponent("missing-python"), backendURL: backend)
        defer { missing.shutdown() }
        missing.setDemo(false)
        try check("missing environment blocks live controls", missing.errorCode == "missing_dependency" &&
                  !missing.fresh && !missing.canControl && !missing.canSetHeaterOff)
        missing.setDemo(true)
        try check("demo needs no Python installation", missing.fresh && missing.canControl)
    }

    static func start() async throws {
        try fault()
        let before = lines("sessions")
        let requests = lines("requests")
        client.setDemo(false)
        try await wait("new disconnected worker") {
            !client.demo && client.canScan && lines("sessions").count == before.count + 1
        }
        let sessions = lines("sessions")
        try check("unique session, no automatic discovery", Set(sessions).count == sessions.count &&
                  lines("requests") == requests && client.devices.isEmpty && !client.canControl)
        try check("live mode discards demo data", !client.fresh && client.snapshot.batteryPercent == nil &&
                  client.snapshot.heaterMode == nil)
    }

    static func connect() async throws {
        let before = lines("requests").count
        client.scan()
        try await wait("scan keeps only current session's devices") {
            !client.pending && client.devices.count == 1 && client.state == "disconnected"
        }
        let device = client.devices[0]
        try check("CoreBluetooth identifier and literal device name", UUID(uuidString: device.id) != nil &&
                  device.name == "S&B VZ <test>")
        client.connect(device.id)
        try await wait("explicit connect completes") { client.canControl }
        try check("connection issues no mutations", Array(lines("requests").dropFirst(before)) == ["scan", "connect"])
        try check("real decoder handles synthetic telemetry and sentinel", client.snapshot.batteryPercent == 73 &&
                  client.snapshot.currentTemperatureC == nil && client.snapshot.targetTemperatureC == 180)
    }

    static func controls() async throws {
        client.setHeaterMode(2)
        try await wait("confirmed boost") { client.canControl && client.snapshot.heaterMode == 2 }
        let before = lines("requests").count
        client.setTarget(196)
        client.setOffset("boost", 31)
        try check("invalid commands rejected locally", !client.pending)
        client.setHeaterMode(0)
        try await wait("confirmed off") { client.canControl && client.snapshot.heaterMode == 0 }
        try check("unsafe edits never dispatched", Array(lines("requests").dropFirst(before)) == ["set_heater_mode"])
        client.setSetting("vibration", false)
        try await wait("confirmed setting") { client.canControl && client.snapshot.vibration == false }
        try fault("unknown-mode")
        client.diagnose()
        try await wait("unrecognized device mode preserved as unknown") {
            client.fresh && !client.pending && client.snapshot.heaterMode == nil
        }
        client.setTarget(185)
        client.setOffset("boost", 10)
        client.setHeaterMode(1)
        try check("unknown heater mode blocks increases", !client.pending && client.canSetHeaterOff)
        try fault()
        client.setHeaterMode(0)
        try await wait("explicit off recovers known mode") { client.canControl && client.snapshot.heaterMode == 0 }
        try fault("ambiguous")
        client.setTarget(190)
        try await wait("ambiguous write invalidates session") {
            !client.pending && client.snapshot.sessionUncertain && !client.canControl && !client.fresh
        }
        try fault()
        let uncertain = lines("requests").count
        try check("only emergency off available", client.canSetHeaterOff)
        client.setTarget(180)
        client.setHeaterMode(1)
        client.setHeaterMode(0)
        try await wait("emergency off remains unconfirmed") {
            !client.pending && !client.canSetHeaterOff && client.snapshot.confirmation == "unknown"
        }
        client.setHeaterMode(0)
        client.disconnect()
        try await wait("disconnect clears telemetry") {
            client.canScan && !client.fresh && client.snapshot.batteryPercent == nil && client.snapshot.heaterMode == nil
        }
        try check("exactly one off in uncertain session",
                  Array(lines("requests").dropFirst(uncertain)) == ["set_heater_mode", "disconnect"])
    }

    static func failures() async throws {
        try await connect()
        try fault("silence")
        client.diagnose()
        try await wait("a stalled worker cannot keep telemetry fresh") {
            !client.fresh && !client.canControl && client.snapshot.batteryPercent == nil
        }
        try fault()
        client.setHeaterMode(0)
        try await wait("off after a short gap preserves later off if confirmed") {
            client.canControl && client.canSetHeaterOff && client.snapshot.heaterMode == 0
        }
        let requests = lines("requests")
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.post(name: event, object: nil)
        }
        try await wait("sleep and wake invalidate without reconnect or replay") {
            client.state == "disconnected" && client.canScan && !client.fresh &&
            !client.canSetHeaterOff && client.devices.isEmpty && lines("requests") == requests
        }
        client.setDemo(true)
        try await wait("demo restored independently") { client.demo && client.fresh }
        for action in ["crash", "invalid-snapshot", "overlong"] {
            try await start()
            try await connect()
            try fault(action)
            client.diagnose()
            try await wait("controls and telemetry invalidated after \(action)") {
                !client.canControl && !client.fresh && client.snapshot.batteryPercent == nil &&
                    client.snapshot.heaterMode == nil && client.errorCode != nil
            }
            client.setDemo(true)
            try await wait("demo restored after \(action)") { client.demo && client.fresh }
        }
    }

    static func main() async {
        do {
            try decoder()
            try demo()
            try await idleWorker()
            try await start()
            try await connect()
            try await controls()
            try await failures()
            try await start()
            client.shutdown()
            try check("shutdown blocks new commands", !client.fresh && !client.canControl && !client.canScan)
            print("MACOS_CLIENT_OK \(checks)")
        } catch {
            print("FAIL \(error), state=\(client.state), error=\(client.errorMessage ?? "none")")
            client.shutdown()
            exit(1)
        }
    }
}
