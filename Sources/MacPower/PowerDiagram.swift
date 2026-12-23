import SwiftUI

extension Battery {
    enum Branch { case input, battery, system, devices }

    // Each side of the diagram, top to bottom.
    var sources: [Branch] {
        guard external else { return [.battery] }
        return flow == .discharging ? [.input, .battery] : [.input]
    }

    var sinks: [Branch] {
        var result: [Branch] = [.system]
        if deviceWatts != nil { result.append(.devices) }
        if external, flow == .charging { result.append(.battery) }
        return result
    }

    func watts(_ branch: Branch) -> Double? {
        switch branch {
        case .input: inputWatts
        case .battery: batteryWatts.map(abs)
        case .system: systemWatts
        case .devices: deviceWatts
        }
    }

    // Compare branches on the same side of the diagram. Sensors can update
    // at different times, so never balance one side against the other.
    func share(_ branch: Branch, of side: [Branch]) -> Double? {
        let readings = side.compactMap(watts).filter { $0.isFinite && $0 >= 0 }
        let total = readings.reduce(0, +)
        guard side.count > 1, readings.count == side.count, total > 0, let own = watts(branch) else { return nil }
        return own / total
    }
}

struct PowerDiagram: View {
    let battery: Battery
    let batterySymbol: String
    let colors: MonitorColors
    private var loadColor: Color { colors.liveLoad(battery.systemWatts) }
    private var accent: Color { colors.battery(battery.flow) }
    private let nodeHeight: CGFloat = 62
    private let gap: CGFloat = 8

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
                    .foregroundStyle(colors.secondaryText)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .frame(width: 110, height: nodeHeight)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func node(_ branch: Battery.Branch, source: Bool) -> some View {
        switch branch {
        case .input:
            node("Input", "bolt.fill", battery.inputWatts, amps: battery.inputAmps, volts: battery.inputVolts)
        case .battery:
            let title = !source ? "To battery" : battery.flow == .discharging ? "From battery" : "Battery"
            node(title, batterySymbol, battery.batteryWatts.map(abs), tint: accent,
                 amps: battery.batteryAmps, volts: battery.batteryVolts)
        case .system:
            node("System", "laptopcomputer", battery.systemWatts, tint: loadColor)
                .help("System power is blue below 20 W, amber from 20 W and red from 40 W.")
        case .devices:
            node("USB devices", "cable.connector", battery.deviceWatts, tint: colors.devices)
                .help("Power supplied to devices on the USB-C ports, such as a charging phone. Not counted in System.")
        }
    }

    private var batteryAside: Bool {
        battery.external && !battery.sources.contains(.battery) && !battery.sinks.contains(.battery)
            && (battery.batteryAmps != nil || battery.batteryVolts != nil)
    }

    var body: some View {
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                VStack(spacing: gap) {
                    ForEach(battery.sources, id: \.self) { node($0, source: true) }
                }
                connectors
                VStack(spacing: gap) {
                    ForEach(battery.sinks, id: \.self) { node($0, source: false) }
                }
            }
            if batteryAside {
                HStack {
                    Text("Battery")
                    Spacer()
                    Text(amount(battery.batteryAmps.map(abs), "A", digits: 2))
                    Text("·")
                    Text(amount(battery.batteryVolts, "V"))
                    Text("·")
                    Text(amount(battery.batteryWatts.map(abs)))
                }
                .foregroundStyle(colors.secondaryText)
                .accessibilityElement(children: .combine)
            }
        }
        .help("Arrows show power flow. Thicker arrows carry more power. Sensors may update at different times.")
    }

    private struct Lane {
        let from: CGFloat
        let to: CGFloat
        let width: CGFloat
        let color: Color
        var head = true
    }

    private func tint(_ branch: Battery.Branch) -> Color {
        switch branch {
        case .input: .primary
        case .battery: accent
        case .system: loadColor
        case .devices: colors.devices
        }
    }

    private func flowing(_ branch: Battery.Branch) -> Bool { (battery.watts(branch) ?? 0) > 0 }

    private func width(_ branch: Battery.Branch, of side: [Battery.Branch]) -> CGFloat {
        guard side.count > 1 else { return 6 }
        return battery.share(branch, of: side).map { 3 + 8 * $0 } ?? 4
    }

    private func offsets(_ count: Int, _ spacing: CGFloat) -> [CGFloat] {
        (0..<count).map { (CGFloat($0) - CGFloat(count - 1) / 2) * spacing }
    }

    private func draw(_ lanes: [Lane]) -> some View {
        ZStack {
            Color.clear
            ForEach(Array(lanes.enumerated()), id: \.offset) { _, lane in
                FlowArrow(from: lane.from, to: lane.to, width: lane.width, head: lane.head).fill(lane.color)
            }
        }
    }

    private var connectors: some View {
        let sources = battery.sources, sinks = battery.sinks
        let pitch = nodeHeight + gap
        let left = offsets(sources.count, pitch), right = offsets(sinks.count, pitch)
        let junction = sources.count > 1 && sinks.count > 1
        var tails: [Lane] = [], arrows: [Lane] = []
        if junction {
            // Two sources feeding two sinks meet in the middle and fan out again.
            for (index, source) in sources.enumerated() where flowing(source) && sinks.contains(where: flowing) {
                tails.append(Lane(from: left[index], to: offsets(sources.count, 6)[index],
                                  width: width(source, of: sources), color: tint(source), head: false))
            }
            for (index, sink) in sinks.enumerated() where flowing(sink) && sources.contains(where: flowing) {
                arrows.append(Lane(from: offsets(sinks.count, 6)[index], to: right[index],
                                   width: width(sink, of: sinks), color: tint(sink)))
            }
        } else {
            let fan = sinks.count > 1
            for (i, source) in sources.enumerated() {
                for (j, sink) in sinks.enumerated() where flowing(source) && flowing(sink) {
                    arrows.append(Lane(from: fan ? offsets(sinks.count, 10)[j] : left[i],
                                       to: fan ? right[j] : offsets(sources.count, 18)[i],
                                       width: fan ? width(sink, of: sinks) : width(source, of: sources),
                                       color: fan || sources == [.input] ? tint(sink) : tint(source)))
                }
            }
        }
        let rows = max(sources.count, sinks.count)
        return HStack(spacing: 0) {
            if junction { draw(tails) }
            draw(arrows)
        }
        .frame(height: rows > 1 ? CGFloat(rows - 1) * pitch + gap : 24)
        .accessibilityHidden(true)
    }
}

private struct FlowArrow: Shape {
    let from: CGFloat
    let to: CGFloat
    let width: CGFloat
    let head: Bool

    func path(in rect: CGRect) -> Path {
        let start = rect.midY + from
        let end = rect.midY + to
        let tip = head ? rect.maxX - 10 : rect.maxX
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: start - width / 2))
        path.addCurve(to: CGPoint(x: tip, y: end - width / 2),
                      control1: CGPoint(x: rect.midX, y: start - width / 2),
                      control2: CGPoint(x: rect.midX - 10, y: end - width / 2))
        if head {
            path.addLine(to: CGPoint(x: tip, y: end - width / 2 - 3))
            path.addLine(to: CGPoint(x: rect.maxX, y: end))
            path.addLine(to: CGPoint(x: tip, y: end + width / 2 + 3))
        }
        path.addLine(to: CGPoint(x: tip, y: end + width / 2))
        path.addCurve(to: CGPoint(x: rect.minX, y: start + width / 2),
                      control1: CGPoint(x: rect.midX - 10, y: end + width / 2),
                      control2: CGPoint(x: rect.midX, y: start + width / 2))
        path.closeSubpath()
        return path
    }
}
