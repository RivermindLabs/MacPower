import SwiftUI

extension Pressure {
    var title: String {
        switch self {
        case .normal: "Bình thường"
        case .warning: "Cao"
        case .critical: "Rất cao"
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
                Text("Đang dùng").foregroundStyle(.secondary)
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
            row("Ứng dụng", memory.apps, .blue)
            row("Hệ thống (wired)", memory.wired, .indigo)
            row("Đã nén", memory.compressed, .teal)
            row("Khả dụng ước tính", memory.available, .secondary.opacity(0.4))
            Divider()
            HStack {
                Text("Áp lực bộ nhớ").fontWeight(.semibold)
                Spacer()
                Circle().fill(memory.pressure?.color ?? .secondary).frame(width: 9, height: 9)
                Text(memory.pressure?.title ?? "Chưa rõ")
            }.accessibilityElement(children: .combine)
            HStack {
                Text("Swap đang dùng")
                Spacer()
                Text(amount(memory.swap, "GB"))
            }.help("Dung lượng ổ đĩa đang được dùng làm bộ nhớ hoán đổi.")
            Divider()
            Trends(kind: .ram, history: history)
        }
    }
}
