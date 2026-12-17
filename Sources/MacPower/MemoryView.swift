import SwiftUI

extension Pressure {
    var title: String {
        switch self {
        case .normal: "Normal"
        case .warning: "High"
        case .critical: "Critical"
        }
    }

    var color: Color {
        switch self {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
}

struct MemoryView: View {
    let memory: Memory
    let history: History

    private func row(_ name: String, _ value: Double?, _ color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(name)
            Spacer()
            Text(amount(value, "GB")).fontWeight(.medium)
        }.accessibilityElement(children: .combine)
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(amount(memory.used, "GB")).font(.system(size: 24, weight: .semibold, design: .rounded))
                Text("/ " + amount(memory.total, "GB", digits: 0)).foregroundStyle(.secondary)
                Spacer()
                Text("In use").foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                let scale = geo.size.width / max(1, memory.total, memory.used ?? 0)
                HStack(spacing: 0) {
                    Color.blue.frame(width: (memory.apps ?? 0) * scale)
                    Color.indigo.frame(width: (memory.wired ?? 0) * scale)
                    Color.teal.frame(width: (memory.compressed ?? 0) * scale)
                    Color.secondary.opacity(0.18)
                }.clipShape(Capsule())
            }.frame(height: 14).accessibilityHidden(true)
            row("App memory", memory.apps, .blue)
            row("Wired memory", memory.wired, .indigo)
            row("Compressed", memory.compressed, .teal)
            row("Available (estimated)", memory.available, .secondary.opacity(0.4))
            Divider()
            HStack {
                Text("Memory pressure").fontWeight(.semibold)
                Spacer()
                Circle().fill(memory.pressure?.color ?? .secondary).frame(width: 9, height: 9)
                Text(memory.pressure?.title ?? "Unknown")
            }.accessibilityElement(children: .combine)
            HStack {
                Text("Swap used")
                Spacer()
                Text(amount(memory.swap, "GB"))
            }.help("Disk space currently used for swap.")
            Divider()
            Trends(kind: .ram, history: history)
        }
    }
}
