// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct Controls: View {
    @ObservedObject var client: VeazyClient
    @State private var edited: Int?
    private var data: VeazySnapshot { client.snapshot }
    private var base: Int? { data.targetTemperatureC.map { Int($0.rounded()) } }
    private var draft: Int { edited ?? base ?? 40 }
    private var dirty: Bool { edited != nil && Double(draft) != data.targetTemperatureC }
    private var blocked: Bool {
        var next = data
        next.targetTemperatureC = Double(draft)
        return (next.proposedTarget ?? .infinity) > 210
    }

    var body: some View {
        VStack(spacing: 12) {
            TargetDial(data: data)
            HStack(spacing: 6) {
                modeButton(0, "power", tr("Uit", "Off"))
                modeButton(1, "flame.fill", tr("Verwarm", "Heat"))
                modeButton(2, "bolt.fill", "Boost")
                modeButton(3, "bolt.horizontal.fill", "Superboost")
            }
            if base != nil {
                editor
            }
            if dirty && blocked {
                hint(tr("Met de actieve boost komt dit doel boven 210 °C.", "With the active boost this target exceeds 210 °C."))
            } else if dirty {
                hint(tr("Pas je nieuwe basisdoel toe voordat je verwarmt.", "Apply your new base temperature before heating."))
            } else if !allowed(2) || !allowed(3) {
                hint(tr("Boost is begrensd tot 210 °C. Verlaag de basis of de verhoging in Instellingen.",
                        "Boost is limited to 210 °C. Lower the base or the offset in Settings."))
            }
        }
        .onChange(of: data.targetTemperatureC) { _, _ in edited = nil }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func allowed(_ mode: Int) -> Bool {
        var next = data
        next.heaterMode = mode
        return data.heaterMode != nil && (next.proposedTarget ?? .infinity) <= 210
    }

    private func modeButton(_ mode: Int, _ icon: String, _ label: String) -> some View {
        let active = data.heaterMode == mode
        let enabled = mode == 0 ? client.canSetHeaterOff : client.canControl && !dirty && allowed(mode)
        let accent = Color.mode(mode)
        return Button {
            client.setHeaterMode(mode)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(height: 18)
                Text(label).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(active ? (mode == 0 ? Color.white : .black) : .primary)
            .frame(maxWidth: .infinity, minHeight: 55)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 12).fill(mode == 0 ? Color(white: 0.32) : accent)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(accent.opacity(mode == 0 ? 0 : 0.08))
                        .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(mode > 0 && !allowed(mode) ? tr("Doel onbekend of boven 210 °C", "Target unknown or above 210 °C") : label)
    }

    private var editor: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                Text(tr("Basistemperatuur", "Base temperature")).font(.system(size: 13, weight: .medium))
                Spacer()
                RoundButton(symbol: "minus", label: tr("Verlagen", "Decrease"), size: 28) { edited = max(40, draft - 1) }
                    .disabled(draft <= 40)
                Text("\(draft) °C").font(.system(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit().frame(minWidth: 56)
                RoundButton(symbol: "plus", label: tr("Verhogen", "Increase"), size: 28) { edited = min(210, draft + 1) }
                    .disabled(draft >= 210)
            }
            HStack(spacing: 12) {
                Slider(value: Binding(get: { Double(draft) }, set: { edited = Int($0.rounded()) }),
                       in: 40...210) { Text(tr("Basistemperatuur", "Base temperature")) }
                    .labelsHidden().tint(Color.ember)
                Button(tr("Toepassen", "Apply")) { client.setTarget(draft) }
                    .buttonStyle(.borderedProminent).disabled(!dirty || blocked)
            }
        }
        .card().disabled(!client.canControl || data.heaterMode == nil)
    }
}

private struct TargetDial: View {
    let data: VeazySnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var active: Bool { (data.heaterMode ?? 0) > 0 }
    private var accent: Color { Color.mode(data.heaterMode) }
    private var pulse: Bool {
        active && data.setpointReached == false && data.confirmation == "confirmed" && !reduceMotion
    }
    private var status: String {
        if data.confirmation == "pending" { return tr("Wacht op bevestiging", "Awaiting confirmation") }
        guard let mode = data.heaterMode else { return tr("Status onbekend", "State unknown") }
        if mode == 0 { return tr("Verwarming uit", "Heater off") }
        if data.setpointReached == true { return tr("Doel bereikt", "Target reached") }
        switch mode {
        case 2: return "Boost"
        case 3: return "Superboost"
        default: return tr("Verwarmen", "Heating")
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !pulse)) { context in
                    let phase = pulse ? 0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * 3.2) : 0
                    ring(phase: phase)
                }
                VStack(spacing: 3) {
                    Text(tr("Effectief doel", "Effective target")).captionLabel()
                    Text(degrees(data.effectiveTargetTemperatureC))
                        .font(.system(size: 47, weight: .medium, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.72).lineLimit(1)
                        .frame(width: 149)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: data.effectiveTargetTemperatureC)
                    Text(status).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(active && scheme == .dark ? accent : .primary)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background((active ? accent : Color.secondary).opacity(0.14), in: Capsule())
                }
                .offset(y: 8)
                HStack {
                    Text("40°")
                    Spacer()
                    Text("210°")
                }.font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    .frame(width: 223).offset(y: 78)
            }
            .frame(maxWidth: .infinity).frame(height: 180)
            DataRow(tr("Gemeten", "Measured"), data.currentTemperatureC.map { degrees($0) + "C" } ??
                    tr("Niet beschikbaar", "Not available"))
                .padding(.horizontal, 3).padding(.top, 5)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func ring(phase: Double) -> some View {
        let fraction = min(1.0, max(0, ((data.effectiveTargetTemperatureC ?? 40) - 40) / 170))
        let stroke = StrokeStyle(lineWidth: 8, lineCap: .round)
        return ZStack {
            Circle().fill(RadialGradient(colors: [accent.opacity(active ? 0.15 + phase * 0.08 : 0.055), .clear],
                                         center: .center, startRadius: 12, endRadius: 98))
            Circle().trim(from: 0, to: 0.75).stroke(.primary.opacity(0.09), style: stroke)
            if data.effectiveTargetTemperatureC != nil {
                Circle().trim(from: 0, to: max(0.001, 0.75 * fraction))
                    .stroke(AngularGradient(colors: [Color.ember, active ? accent : .ember, accent, Color.ember],
                                            center: .center, startAngle: .degrees(0), endAngle: .degrees(270)), style: stroke)
                    .shadow(color: accent.opacity(active ? 0.38 + phase * 0.52 : 0.2), radius: 4 + phase * 6)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.36), value: fraction)
            }
            ForEach(0...34, id: \.self) { i in
                Capsule().fill(.primary.opacity(i % 2 == 0 ? 0.3 : 0.13))
                    .frame(width: i % 2 == 0 ? 5 : 3, height: 1)
                    .offset(x: 82).rotationEffect(.degrees(Double(i) * 270 / 34))
            }
        }
        .frame(width: 188, height: 188)
        .rotationEffect(.degrees(135)).offset(y: 11)
        .accessibilityHidden(true)
    }
}
