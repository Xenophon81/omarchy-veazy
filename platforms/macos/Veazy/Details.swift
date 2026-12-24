// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct DeviceSettings: View {
    @ObservedObject var client: VeazyClient
    private var data: VeazySnapshot { client.snapshot }

    var body: some View {
        if client.fresh {
            VStack(alignment: .leading, spacing: 9) {
                Text(tr("Verhoging per modus", "Temperature offsets")).captionLabel()
                if let value = data.boostOffsetC {
                    NumberSetting(title: "Boost", value: value, range: 1...99, suffix: " °C") {
                        client.setOffset("boost", $0)
                    }
                }
                if let value = data.superboostOffsetC {
                    NumberSetting(title: "Superboost", value: value, range: 1...99, suffix: " °C") {
                        client.setOffset("superboost", $0)
                    }
                }
                Text(tr("Elke verhoging telt apart bij de basis. Het effectieve doel mag maximaal 210 °C zijn.",
                        "Each offset is added separately to the base. The effective target is limited to 210 °C."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.card().disabled(!client.canControl)
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("Apparaat", "Device")).captionLabel()
                if let value = data.brightness {
                    NumberSetting(title: tr("Helderheid", "Brightness"), value: value, range: 1...9, suffix: "") {
                        client.setBrightness($0)
                    }
                }
                setting("vibration", tr("Trillen", "Vibration"), data.vibration)
                setting("boost_visualization", tr("Boost weergeven", "Show boost"), data.boostVisualization)
                setting("boost_timeout_disabled", tr("Boost-time-out uitschakelen", "Disable boost timeout"), data.boostTimeoutDisabled)
                setting("permanent_bluetooth", tr("Bluetooth altijd aan", "Always-on Bluetooth"), data.permanentBluetooth)
                setting("charge_current_optimization", tr("Laadstroom optimaliseren", "Optimize charging current"), data.chargeCurrentOptimization)
                setting("charge_voltage_limit", tr("Laadspanning begrenzen", "Limit charging voltage"), data.chargeVoltageLimit)
            }.card().disabled(!client.canControl)
        } else {
            ContentUnavailableView(tr("Geen actuele gegevens", "No current data"), systemImage: "slider.horizontal.3",
                                   description: Text(tr("Verbind je Veazy bij Bediening.", "Connect your Veazy under Control.")))
        }
    }

    @ViewBuilder private func setting(_ name: String, _ label: String, _ value: Bool?) -> some View {
        if let value {
            Toggle(isOn: Binding(get: { value }, set: { client.setSetting(name, $0) })) {
                Text(label).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct NumberSetting: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let suffix: String
    let apply: (Int) -> Void
    @State private var draft: Int?
    var body: some View {
        let displayed = draft ?? value
        HStack(spacing: 7) {
            Text(title)
            Spacer()
            Text("\(displayed)\(suffix)").monospacedDigit()
            Stepper(title, value: Binding(get: { displayed }, set: { draft = $0 }), in: range)
                .labelsHidden()
            Button(tr("Pas toe", "Apply")) { apply(displayed) }
                .controlSize(.small).disabled(displayed == value)
        }
        .onChange(of: value) { _, _ in draft = nil }
    }
}

struct AboutView: View {
    @ObservedObject var client: VeazyClient
    private var data: VeazySnapshot { client.snapshot }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        if client.fresh {
            VStack(spacing: 9) {
                DataRow(tr("Firmware", "Firmware"), data.firmwareVersion)
                DataRow(tr("Serienummer", "Serial number"), data.serialNumber)
                DataRow(tr("Verwarmingsduur", "Heater runtime"), data.heaterRuntimeMinutes.map { "\($0) min" })
                DataRow(tr("Laadtijd", "Charging time"), data.chargingTimeMinutes.map { "\($0) min" })
                if let code = data.analysisCode, let category = data.analysisCategory {
                    DataRow(tr("Analysecode / categorie", "Analysis code / category"), "\(code) / \(category)")
                }
                Divider()
                HStack {
                    Button(tr("Diagnostiek uitlezen", "Read diagnostics")) { client.diagnose() }
                    Spacer()
                    Button(tr("Vind mijn Veazy", "Find my Veazy")) { client.findDevice() }
                        .help(tr("Laat je Veazy oplichten en trillen", "Flash and vibrate your Veazy"))
                }.controlSize(.small).disabled(!client.canControl)
            }.card()
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 50, height: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Veazy \(version)").font(.headline)
                    Text(tr("Voor macOS · lokale preview", "For macOS · local preview")).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text(tr("Onafhankelijk project. De boog toont het doel in °C. Zonder meetwaarde blijft de werkelijke temperatuur onbekend.",
                    "Independent project. The dial shows the target in °C. Actual temperature is unknown without a measurement."))
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Text(tr("Protocol en vormgeving", "Protocol and visual inspiration")).captionLabel()
            Link("Reactive Volcano App by Tristan Teufel",
                 destination: URL(string: "https://github.com/firsttris/reactive-volcano-app")!)
            Link(tr("Broncode van Veazy", "Veazy source code"),
                 destination: URL(string: "https://github.com/Xenophon81/omarchy-veazy")!)
            Text("AGPL-3.0-only").foregroundStyle(.secondary)
        }.font(.system(size: 12)).card()
    }
}
