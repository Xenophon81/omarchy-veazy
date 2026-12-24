// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

struct VeazyDevice: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
}

struct VeazySnapshot: Decodable, Equatable {
    var batteryPercent: Int?
    var charging: Bool?
    var currentTemperatureC: Double?
    var targetTemperatureC: Double?
    var effectiveTargetTemperatureC: Double?
    var boostOffsetC: Int?
    var superboostOffsetC: Int?
    var heaterMode: Int?
    var setpointReached: Bool?
    var brightness: Int?
    var vibration: Bool?
    var chargeCurrentOptimization: Bool?
    var chargeVoltageLimit: Bool?
    var boostVisualization: Bool?
    var boostTimeoutDisabled: Bool?
    var permanentBluetooth: Bool?
    var firmwareVersion: String?
    var serialNumber: String?
    var heaterRuntimeMinutes: Int?
    var chargingTimeMinutes: Int?
    var analysisCode: Int?
    var analysisCategory: Int?
    var applicationValid: Bool?
    var statusAgeMs: Int?
    var pendingCommand: String?
    var confirmation = "unknown"
    var sessionUncertain = false
    var stale = true

    static let demo = VeazySnapshot(
        batteryPercent: 82, charging: true, targetTemperatureC: 185, effectiveTargetTemperatureC: 185,
        boostOffsetC: 15, superboostOffsetC: 25, heaterMode: 0, setpointReached: false,
        brightness: 7, vibration: true, chargeCurrentOptimization: false, chargeVoltageLimit: false,
        boostVisualization: true, boostTimeoutDisabled: false, permanentBluetooth: false,
        firmwareVersion: "DEMO", serialNumber: "DEMO-VEAZY", heaterRuntimeMinutes: 45,
        chargingTimeMinutes: 67, applicationValid: true, statusAgeMs: 0, confirmation: "confirmed",
        stale: false
    )

    // Preserve the information needed for a single explicit unconfirmed off request.
    var expired: Self {
        Self(applicationValid: applicationValid, pendingCommand: pendingCommand,
             confirmation: "unknown", sessionUncertain: sessionUncertain)
    }

    // Preview only. Live display and confirmation always come from the backend.
    var proposedTarget: Double? {
        guard let base = targetTemperatureC, let mode = heaterMode else { return nil }
        switch mode {
        case 0, 1: return base
        case 2: return boostOffsetC.map { base + Double($0) }
        case 3: return superboostOffsetC.map { base + Double($0) }
        default: return nil
        }
    }

    func validate() throws {
        func check<T>(_ value: T?, _ range: ClosedRange<T>) throws {
            if let value, !range.contains(value) { throw InvalidMessage() }
        }
        try check(currentTemperatureC, 0...300)
        try check(targetTemperatureC, 40...210)
        try check(effectiveTargetTemperatureC, 40...309)
        try check(boostOffsetC, 1...99)
        try check(superboostOffsetC, 1...99)
        try check(heaterMode, 0...3)
        try check(batteryPercent, 0...100)
        try check(brightness, 1...9)
        try check(heaterRuntimeMinutes, 0...0xffffff)
        try check(chargingTimeMinutes, 0...0xffffff)
        try check(analysisCode, 0...255)
        try check(analysisCategory, 0...255)
        try check(statusAgeMs, 0...Int(Int32.max))
        guard ["unknown", "confirmed", "pending"].contains(confirmation),
              [firmwareVersion, serialNumber, pendingCommand].compactMap({ $0 }).allSatisfy(validText)
        else { throw InvalidMessage() }
    }
}

private func validText(_ string: String) -> Bool {
    string.unicodeScalars.count <= 128 &&
        string.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
}

struct InvalidMessage: Error {}

struct WorkerError: Decodable {
    let code: String
    let message: String

    func validate() throws {
        guard validText(code), message.unicodeScalars.count <= 1024 else { throw InvalidMessage() }
    }
}

// Decode only fields consumed by this client. Device and diagnostic payloads in
// command results are redundant with the validated events emitted by the worker.
enum WorkerMessage {
    case state(String, Bool)
    case snapshot(VeazySnapshot)
    case devices([VeazyDevice])
    case error(WorkerError)
    case reply(id: String, failure: WorkerError?, confirmation: String?)

    private struct Header: Decodable {
        let session: String
        let version: Int
        let event: String?
        let id: String?
    }
    private struct Event<T: Decodable>: Decodable { let data: T }
    private struct State: Decodable { let state: String; let busy: Bool }
    private struct Devices: Decodable { let devices: [VeazyDevice] }
    private struct Reply: Decodable {
        struct Result: Decodable { let confirmation: String? }
        let ok: Bool
        let error: WorkerError?
        let result: Result?
    }

    static func decode(_ line: Data, session: String) throws -> Self? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let header = try decoder.decode(Header.self, from: line)
        guard header.session == session else { return nil }
        guard header.version == 1, (header.id == nil) != (header.event == nil) else {
            throw InvalidMessage()
        }
        switch header.event {
        case "state":
            let data = try decoder.decode(Event<State>.self, from: line).data
            guard ["disconnected", "scanning", "connecting", "initializing", "ready",
                   "disconnecting", "error"].contains(data.state) else { throw InvalidMessage() }
            return .state(data.state, data.busy)
        case "snapshot":
            let snapshot = try decoder.decode(Event<VeazySnapshot>.self, from: line).data
            try snapshot.validate()
            return .snapshot(snapshot)
        case "devices":
            let devices = try decoder.decode(Event<Devices>.self, from: line).data.devices
            guard devices.count <= 64, Set(devices.map(\.id)).count == devices.count,
                  devices.allSatisfy({ !$0.id.isEmpty && validText($0.id) && validText($0.name) })
            else { throw InvalidMessage() }
            return .devices(devices)
        case "error":
            let error = try decoder.decode(Event<WorkerError>.self, from: line).data
            try error.validate()
            return .error(error)
        case nil:
            guard let id = header.id, !id.isEmpty, id.utf8.count <= 64 else { throw InvalidMessage() }
            let reply = try decoder.decode(Reply.self, from: line)
            guard reply.ok == (reply.error == nil), reply.ok == (reply.result != nil) else {
                throw InvalidMessage()
            }
            try reply.error?.validate()
            if let value = reply.result?.confirmation, !["confirmed", "unknown"].contains(value) {
                throw InvalidMessage()
            }
            return .reply(id: id, failure: reply.error, confirmation: reply.result?.confirmation)
        default:
            throw InvalidMessage()
        }
    }
}

struct WorkerLines {
    private var line = Data()

    mutating func receive(_ chunk: Data, session: String) throws -> [WorkerMessage] {
        var messages: [WorkerMessage] = []
        for byte in chunk {
            if byte == 10 {
                if !line.isEmpty, let message = try WorkerMessage.decode(line, session: session) {
                    messages.append(message)
                }
                line.removeAll(keepingCapacity: true)
            } else {
                guard line.count < 32_768 else { throw InvalidMessage() }
                line.append(byte)
            }
        }
        return messages
    }
}
