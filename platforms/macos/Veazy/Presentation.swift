// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

func tr(_ nl: String, _ en: String) -> String {
    Bundle.main.preferredLocalizations.first == "nl" ? nl : en
}

func degrees(_ value: Double?) -> String {
    guard let value else { return "—" }
    return value.formatted(.number.precision(.fractionLength(0...1))) + "°"
}

extension Color {
    static let ember = Color(red: 1, green: 0.49, blue: 0.11)
    static let boost = Color(red: 0.60, green: 0.37, blue: 1)
    static let superboost = Color(red: 0.95, green: 0.25, blue: 0.52)
    static func mode(_ mode: Int?) -> Color {
        switch mode {
        case 2: return .boost
        case 3: return .superboost
        default: return .ember
        }
    }
}

extension View {
    func card() -> some View {
        self.padding(13)
            .background(.primary.opacity(0.042), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.07)))
    }

    func captionLabel() -> some View {
        self.font(.system(size: 10, weight: .semibold)).textCase(.uppercase).tracking(0.8)
            .foregroundStyle(.secondary)
    }
}

extension VeazyClient {
    var connectionText: String {
        if demo { return tr("Demo · simulatie", "Demo · simulated") }
        switch state {
        case "scanning": return tr("Zoeken…", "Searching…")
        case "connecting": return tr("Verbinden…", "Connecting…")
        case "initializing": return tr("Status uitlezen…", "Reading device…")
        case "disconnecting": return tr("Verbinding verbreken…", "Disconnecting…")
        case "ready": return fresh ? tr("Verbonden", "Connected") : tr("Onbevestigd", "Unconfirmed")
        case "error": return tr("Verbindingsfout", "Connection error")
        default: return tr("Niet verbonden", "Not connected")
        }
    }

    var message: String? {
        guard let code = errorCode else { return errorMessage }
        switch code {
        case "missing_dependency", "backend_stopped":
            return tr("De Bluetooth-service is niet beschikbaar. Voer scripts/setup-macos uit en probeer opnieuw.",
                      "Bluetooth helper unavailable. Run scripts/setup-macos and try again.")
        case "effective_limit": return tr("Het effectieve doel mag maximaal 210 °C zijn.", "The effective target cannot exceed 210 °C.")
        case "unsupported_model", "invalid_gatt", "invalid_application":
            return tr("Dit apparaat is niet herkend als een ondersteunde Veazy.", "This device was not recognized as a supported Veazy.")
        case "session_ended", "connection_lost":
            return tr("Verbinding verbroken. Verwarmingsstatus onbekend.", "Connection lost. Heater state unknown.")
        case "unknown_status", "read_timeout", "write_uncertain", "confirmation_timeout", "uncertain_session", "request_timeout":
            return tr("Uitkomst onbekend. Verbreek de verbinding en verbind opnieuw.", "Outcome unknown. Disconnect and reconnect.")
        case "unconfirmed":
            if demo { return tr("Vindactie gesimuleerd. Je echte Veazy blijft ongewijzigd.", "Simulated find request. No device was contacted.") }
            return tr("Opdracht verzonden. Uitkomst onbevestigd.", "Command sent. Result unconfirmed.")
        case "bluetooth_error":
            if errorMessage == "Bluetooth device is turned off" {
                return tr("Schakel Bluetooth in op je Mac en zoek opnieuw.", "Turn Bluetooth on and search again.")
            }
            return tr("Controleer Bluetooth en de toegang voor Veazy in Systeeminstellingen → Privacy en beveiliging → Bluetooth.",
                      "Check Bluetooth and Veazy access in System Settings → Privacy & Security → Bluetooth.")
        default: return errorMessage ?? code
        }
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 26
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold))
                .frame(width: size, height: size)
                .background(.primary.opacity(hovered ? 0.13 : 0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}

struct DataRow: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String?) {
        self.label = label
        self.value = value ?? "—"
    }
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value).monospacedDigit().lineLimit(1).truncationMode(.middle)
        }
        .font(.system(size: 12))
    }
}
