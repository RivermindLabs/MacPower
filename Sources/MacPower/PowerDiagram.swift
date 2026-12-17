import SwiftUI

extension Battery {
    enum PowerRoute { case split, merge, adapter, battery }

    var route: PowerRoute {
        guard external else { return .battery }
        switch flow {
        case .charging: return .split
        case .discharging: return .merge
        case .idle, .unknown: return .adapter
        }
    }

    // Compare branches on the same side of the diagram. Sensors can update
    // at different times, so never compute one reading by subtraction.
    var batteryShare: Double? {
        guard route == .split || route == .merge,
              let other = route == .split ? systemWatts : inputWatts,
              other.isFinite, other > 0,
              let watts = batteryWatts, watts.isFinite else { return nil }
        return abs(watts) / (other + abs(watts))
    }
}

struct PowerColors {
    let scheme: ColorScheme

    var load: Color {
        scheme == .dark ? Color(red: 0.30, green: 0.72, blue: 1)
                        : Color(red: 0, green: 0.36, blue: 0.75)
    }

    func battery(_ flow: Battery.Flow) -> Color {
        switch flow {
        case .charging: scheme == .dark ? .mint : Color(red: 0, green: 0.41, blue: 0.30)
        case .discharging: scheme == .dark ? .orange : Color(red: 0.68, green: 0.29, blue: 0)
        case .idle, .unknown: .primary
        }
    }
}

struct PowerDiagram: View {
    let battery: Battery
    let batterySymbol: String
    let accent: Color
    let secondaryText: Color
    private let nodeHeight: CGFloat = 62
    private let gap: CGFloat = 8
    private var route: Battery.PowerRoute { battery.route }
    @Environment(\.colorScheme) private var scheme
    private var loadColor: Color { PowerColors(scheme: scheme).load }

    private func node(_ title: String, _ symbol: String, _ watts: Double?, tint: Color = .primary,
                      amps: Double? = nil, volts: Double? = nil) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
                Text(title).fontWeight(.medium)
            }
            Text(amount(watts))
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
            if amps != nil || volts != nil {
                Text(amount(amps.map(abs), "A", digits: 2) + " · " + amount(volts, "V"))
                    .font(.system(size: 12))
                    .foregroundStyle(secondaryText)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(width: 110, height: nodeHeight)
        .accessibilityElement(children: .combine)
    }

    private var source: some View {
        node("Input", "bolt.fill", battery.inputWatts,
             amps: battery.inputAmps, volts: battery.inputVolts)
    }

    private var cell: some View {
        let title = switch route {
        case .split: "To battery"
        case .merge: "From battery"
        default: battery.flow == .discharging ? "From battery" : "Battery"
        }
        return node(title, batterySymbol, battery.batteryWatts.map(abs), tint: accent,
                    amps: battery.batteryAmps, volts: battery.batteryVolts)
    }

    private var machine: some View {
        node("System", "laptopcomputer", battery.systemWatts, tint: loadColor)
    }

    var body: some View {
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                VStack(spacing: gap) {
                    if battery.external { source }
                    if route == .battery || route == .merge { cell }
                }
                connectors
                VStack(spacing: gap) {
                    machine
                    if route == .split { cell }
                }
            }
            if route == .adapter && (battery.batteryAmps != nil || battery.batteryVolts != nil) {
                HStack {
                    Text("Battery")
                    Spacer()
                    Text(amount(battery.batteryAmps.map(abs), "A", digits: 2))
                    Text("·")
                    Text(amount(battery.batteryVolts, "V"))
                    Text("·")
                    Text(amount(battery.batteryWatts.map(abs)))
                }
                .foregroundStyle(secondaryText)
                .accessibilityElement(children: .combine)
            }
        }
        .help("Arrows show power flow. Thicker arrows carry more power. Sensors may update at different times.")
    }

    private var connectors: some View {
        let branch = (nodeHeight + gap) / 2
        let share = battery.batteryShare
        let hasInput = (battery.inputWatts ?? 0) > 0
        let hasLoad = (battery.systemWatts ?? 0) > 0
        return ZStack {
            Color.clear
            switch route {
            case .split, .merge:
                let split = route == .split
                if hasInput && hasLoad {
                    FlowArrow(from: split ? -5 : -branch, to: split ? -branch : -9,
                              width: share.map { 3 + 8 * (1 - $0) } ?? 4)
                        .fill(loadColor)
                }
                if split ? hasInput : hasLoad {
                    FlowArrow(from: split ? 5 : branch, to: split ? branch : 9,
                              width: share.map { 3 + 8 * $0 } ?? 4)
                        .fill(accent)
                }
            case .adapter, .battery:
                if hasLoad && (route == .adapter ? hasInput : battery.flow == .discharging) {
                    FlowArrow(from: 0, to: 0, width: 6)
                        .fill(route == .adapter ? loadColor : accent)
                }
            }
        }
        .frame(height: route == .split || route == .merge ? nodeHeight + gap * 2 : 24)
        .accessibilityHidden(true)
    }
}

private struct FlowArrow: Shape {
    let from: CGFloat
    let to: CGFloat
    let width: CGFloat

    func path(in rect: CGRect) -> Path {
        let start = rect.midY + from
        let end = rect.midY + to
        let tip = rect.maxX - 10
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: start - width / 2))
        path.addCurve(to: CGPoint(x: tip, y: end - width / 2),
                      control1: CGPoint(x: rect.midX, y: start - width / 2),
                      control2: CGPoint(x: rect.midX - 10, y: end - width / 2))
        path.addLine(to: CGPoint(x: tip, y: end - width / 2 - 3))
        path.addLine(to: CGPoint(x: rect.maxX, y: end))
        path.addLine(to: CGPoint(x: tip, y: end + width / 2 + 3))
        path.addLine(to: CGPoint(x: tip, y: end + width / 2))
        path.addCurve(to: CGPoint(x: rect.minX, y: start + width / 2),
                      control1: CGPoint(x: rect.midX - 10, y: end + width / 2),
                      control2: CGPoint(x: rect.midX, y: start + width / 2))
        path.closeSubpath()
        return path
    }
}
