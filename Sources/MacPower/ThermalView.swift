import SwiftUI

extension Temperatures {
    var status: String {
        switch state {
        case .nominal: "Normal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }
    }
}

private struct FanView: View {
    let index: Int
    let rpm: Double?
    let colors: MonitorColors

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "fanblades.fill")
                .resizable().scaledToFit()
                .foregroundStyle((rpm ?? 0) > 0 ? colors.cooling : colors.secondaryText)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            Text("Fan \(index)").foregroundStyle(colors.secondaryText)
            Text(amount(rpm, "RPM", digits: 0)).fontWeight(.medium)
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .help("Fan \(index) · " + amount(rpm, "RPM", digits: 0))
    }
}

struct ThermalView: View {
    let heat: Temperatures
    let history: History
    let colors: MonitorColors

    private var gauge: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottom) {
                let arc = Circle().trim(from: 0.5, to: 1)
                let style = StrokeStyle(lineWidth: 9, lineCap: .round)
                arc.stroke(.primary.opacity(0.1), style: style)
                    .frame(width: 130, height: 130).offset(y: 65)
                Circle().trim(from: 0.5, to: 0.5 + min(1, (heat.cpu ?? 0) / 110) / 2)
                    .stroke(colors.thermal(heat.state), style: style)
                    .frame(width: 130, height: 130).offset(y: 65)
                    .opacity(heat.cpu == nil ? 0 : 1)
                VStack(spacing: 0) {
                    Text("CPU average").font(.caption).foregroundStyle(colors.secondaryText)
                    Text(degrees(heat.cpu)).font(.system(size: 26, weight: .semibold, design: .rounded))
                }
            }.frame(height: 76, alignment: .bottom)
            Text(heat.status).fontWeight(.semibold).foregroundStyle(colors.thermal(heat.state))
        }
        .accessibilityElement(children: .combine)
        .help("Average CPU temperature on a 0–110°C scale. The color reflects the macOS thermal state.")
    }

    private func row(_ name: String, _ temperature: Double?, _ color: Color) -> some View {
        HStack {
            Text(name).frame(width: 102, alignment: .leading)
            GeometryReader { geo in
                Capsule().fill(.primary.opacity(0.09))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: geo.size.width * min(1, (temperature ?? 0) / 110))
                    }
            }.frame(height: 7)
            Text(degrees(temperature)).frame(width: 52, alignment: .trailing)
        }.accessibilityElement(children: .combine)
    }

    var body: some View {
        VStack(spacing: 11) {
            HStack {
                FanView(index: 1, rpm: heat.fan0, colors: colors)
                gauge
                FanView(index: 2, rpm: heat.fan1, colors: colors)
            }
            Divider()
            row("Hottest sensor", heat.cores.maximum, colors.cpu)
                .help("Highest CPU sensor temperature in this sample.")
            row("P-cores", heat.cores.performance, colors.cpu)
                .help("Average temperature of the performance cores.")
            row("E-cores", heat.cores.efficiency, colors.cpu)
                .help("Average temperature of the efficiency cores.")
            Divider()
            row("GPU", heat.gpu, colors.gpu)
            row("Battery", heat.battery, colors.secondaryText)
            row("SSD", heat.storage, colors.secondaryText).help("NAND temperature sensor · TH0x")
            Divider()
            Trends(kind: .heat, history: history, colors: colors)
        }
    }
}
