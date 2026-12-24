// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct VeazyPanel: View {
    @ObservedObject var client: VeazyClient
    let height: CGFloat
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var scheme
    enum Page { case control, settings, info }
    @State private var page: Page = .control

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 17).padding(.top, 15).padding(.bottom, 12)
            Picker(tr("Tabblad", "Tab"), selection: $page) {
                Text(tr("Bediening", "Control")).tag(Page.control)
                Text(tr("Instellingen", "Settings")).tag(Page.settings)
                Text(tr("Over", "About")).tag(Page.info)
            }
            .labelsHidden().pickerStyle(.segmented)
            .padding(.horizontal, 16).padding(.bottom, 10)
            if let message = client.message {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(verbatim: message).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    RoundButton(symbol: "xmark", label: tr("Melding sluiten", "Dismiss"), size: 20) { client.clearError() }
                }
                .padding(9).background(.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            ScrollView {
                VStack(spacing: 12) {
                    switch page {
                    case .control:
                        if client.state == "ready" {
                            if client.fresh { Controls(client: client) }
                            else { Unconfirmed(client: client) }
                        } else { connection }
                    case .settings: DeviceSettings(client: client)
                    case .info: AboutView(client: client)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 12)
            }
            .id(page)
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            footer.padding(.horizontal, 17).frame(height: 44)
        }
        .frame(width: 364, height: height)
        .background(scheme == .dark ? Color(red: 0.105, green: 0.105, blue: 0.121) :
                        Color(red: 0.979, green: 0.978, blue: 0.986))
        .onChange(of: client.demo) { _, _ in page = .control }
        .onChange(of: client.snapshot.sessionUncertain) { _, uncertain in
            if uncertain { page = .control }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                .padding(-4).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Veazy").font(.system(size: 18, weight: .bold, design: .rounded))
                HStack(spacing: 5) {
                    Circle().fill(client.demo ? Color.orange : client.fresh ? .green : .secondary)
                        .frame(width: 6, height: 6)
                    Text(client.connectionText).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 3)
            if client.fresh, let number = client.snapshot.batteryPercent {
                let charging = client.snapshot.charging
                let label = charging == true ? tr("Aan het laden", "Charging") :
                    charging == false ? tr("Op accu", "On battery") : tr("Laadstatus onbekend", "Charging unknown")
                HStack(spacing: 5) {
                    BatteryIcon(level: number, charging: charging == true)
                    Text("\(number)%").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                }
                .help(label)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(label) · \(number)%")
                .padding(.trailing, 4)
            } else if client.busy || client.pending {
                ProgressView().controlSize(.small)
            }
            RoundButton(symbol: "xmark", label: tr("Paneel sluiten", "Close panel"), action: dismiss)
        }
    }

    private var connection: some View {
        VStack(spacing: 14) {
            Image(systemName: "antenna.radiowaves.left.and.right")
                .symbolEffect(.variableColor, isActive: client.state == "scanning")
                .font(.system(size: 35, weight: .medium)).foregroundStyle(Color.accentColor)
                .frame(width: 78, height: 78)
                .background(Color.accentColor.opacity(0.1), in: Circle())
                .padding(.top, client.devices.isEmpty ? 26 : 6)
            Text(client.busy ? client.connectionText : tr("Je Veazy verbinden", "Connect your Veazy"))
                .font(.title2.bold())
            Text(tr("Zet je Veazy aan en houd hem dichtbij. De app gebruikt Bluetooth, ook als je via USB-C oplaadt.",
                    "Turn your Veazy on and keep it nearby. The app uses Bluetooth even while charging via USB-C."))
                .foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if client.devices.isEmpty && client.searched && client.canScan && client.message == nil {
                Text(tr("Geen Veazy gevonden. Controleer of een andere app al verbonden is.",
                        "No Veazy found. Check if another app is already connected."))
                    .font(.callout).multilineTextAlignment(.center)
            }
            if client.canScan {
                ForEach(client.devices) { device in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: device.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Text(verbatim: String(device.id.suffix(8))).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(tr("Verbind", "Connect")) { client.connect(device.id) }
                            .buttonStyle(.borderedProminent)
                    }.card()
                }
                Button {
                    client.scan()
                } label: {
                    Label(client.searched ? tr("Opnieuw zoeken", "Search again") : tr("Zoek Veazy", "Find Veazy"),
                          systemImage: "magnifyingglass").frame(minWidth: 140)
                }
                .controlSize(.large).buttonStyle(.borderedProminent)
            }
            Text(tr("Verwarmingsstatus onbekend. Verbinden vraagt alleen gegevens op.",
                    "Heater state unknown. Connecting only requests data."))
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
    }

    private var footer: some View {
        HStack(spacing: 9) {
            if client.demo {
                Button { client.setDemo(false) } label: {
                    Label(tr("Naar Bluetooth", "Use Bluetooth"), systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(.link)
            } else if client.canDisconnect {
                Button { client.disconnect(); page = .control } label: {
                    Label(tr("Verbreek", "Disconnect"), systemImage: "link.badge.minus")
                }.buttonStyle(.link)
            } else {
                Button { client.setDemo(true) } label: {
                    Label(tr("Naar demo", "Use demo"), systemImage: "play.circle")
                }.buttonStyle(.link).disabled(client.busy || client.pending)
            }
            Spacer()
            if client.pending || client.snapshot.confirmation == "pending" {
                ProgressView().controlSize(.mini)
                Text(tr("Even geduld…", "Pending…")).foregroundStyle(.secondary)
            }
            Button(tr("Sluit app", "Quit app")) { NSApp.terminate(nil) }
                .buttonStyle(.plain).foregroundStyle(.secondary).keyboardShortcut("q")
                .help(tr("Stopt alleen de app. De Veazy kan blijven verwarmen.", "Quits the app. Your Veazy may keep heating."))
        }
        .font(.system(size: 12, weight: .medium))
    }
}

private struct BatteryIcon: View {
    let level: Int
    let charging: Bool
    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).strokeBorder(.secondary, lineWidth: 1.1)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(level < 16 && !charging ? Color.red : Color.green)
                    .frame(width: CGFloat(level) / 100 * 21, height: 9).padding(.leading, 2)
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.primary).frame(maxWidth: .infinity)
                }
            }.frame(width: 25, height: 13)
            Capsule().fill(.secondary).frame(width: 2, height: 5)
        }
    }
}

private struct Unconfirmed: View {
    @ObservedObject var client: VeazyClient
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
            Text(tr("Verwarmingsstatus onbekend", "Heater state unknown")).font(.headline)
            Text(tr("De Veazy kan nog verwarmen. Verbreek de verbinding en verbind opnieuw voor een actuele status.",
                    "Your Veazy may still be heating. Disconnect and reconnect to read its status."))
            Button(tr("Verwarming uit aanvragen", "Request heater off")) { client.setHeaterMode(0) }
                .controlSize(.large).disabled(!client.canSetHeaterOff)
            Text(tr("Eén verzoek mogelijk. De uitkomst blijft onbevestigd.",
                    "One request only. The outcome remains unconfirmed.")).font(.caption).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center).card()
    }
}
