import SwiftUI

extension Pressure {
    var title: String {
        switch self {
        case .normal: "Normal"
        case .warning: "High"
        case .critical: "Critical"
        }
    }
}

struct MemoryView: View {
    let memory: Memory
    let history: History
    let colors: MonitorColors

    private func row(_ name: String, _ value: Double?, _ color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(name)
            Spacer()
            Text(amount(value, "GB")).fontWeight(.medium)
        }.accessibilityElement(children: .combine)
    }

    private func segment(_ value: Double?, scale: CGFloat, color: Color) -> some View {
        let width = (value ?? 0) * scale
        return color.frame(width: width).overlay(alignment: .trailing) {
            if width > 2 { Color(nsColor: .windowBackgroundColor).frame(width: 1) }
        }
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(amount(memory.used, "GB")).font(.system(size: 24, weight: .semibold, design: .rounded))
                Text("/ " + amount(memory.total, "GB", digits: 0)).foregroundStyle(colors.secondaryText)
                Spacer()
                Text("In use").foregroundStyle(colors.secondaryText)
            }
            GeometryReader { geo in
                let scale = geo.size.width / max(1, memory.total, memory.used ?? 0)
                HStack(spacing: 0) {
                    segment(memory.apps, scale: scale, color: colors.apps)
                    segment(memory.wired, scale: scale, color: colors.wired)
                    segment(memory.compressed, scale: scale, color: colors.compressed)
                    if memory.available != nil { colors.available }
                }.clipShape(Capsule())
            }.frame(height: 14).accessibilityHidden(true)
            row("App memory", memory.apps, colors.apps)
            row("Wired memory", memory.wired, colors.wired)
            row("Compressed", memory.compressed, colors.compressed)
            row("Available (estimated)", memory.available, colors.available)
            Divider()
            HStack {
                Text("Memory pressure").fontWeight(.semibold)
                Spacer()
                Text(memory.pressure?.title ?? "Unknown")
                    .fontWeight(.semibold).foregroundStyle(colors.pressure(memory.pressure))
            }.accessibilityElement(children: .combine)
            HStack {
                Text("Swap used")
                Spacer()
                Text(amount(memory.swap, "GB"))
            }.help("Disk space currently used for swap.")
            Divider()
            Trends(kind: .ram, history: history, colors: colors)
        }
    }
}
