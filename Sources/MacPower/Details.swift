import SwiftUI

private let locale = Locale(identifier: "vi_VN")

func amount(_ value: Double?, _ unit: String = "W", digits: Int = 1) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.*f", locale: locale, digits, value) + " " + unit
}

struct Details: View {
    static let width: CGFloat = 368
    var battery: Battery?
    var components: Components?
    var loading = true
    var heat = Temperatures()
    var memory = Memory(total: 0)
    var history = History()
    var panel = Panel.power
    var select: @MainActor @Sendable (Panel) -> Void = { _ in }
    @AppStorage("compactMenu") private var compact = false
    @AppStorage("maximumCPU") private var maximumCPU = false
    @AppStorage("hideTemperature") private var hideTemperature = false
    @Environment(\.colorScheme) private var scheme

    private var secondaryText: Color {
        scheme == .dark ? Color(red: 0.68, green: 0.68, blue: 0.70)
                        : Color(red: 0.38, green: 0.38, blue: 0.40)
    }

    private var accent: Color {
        switch battery?.flow {
        case .charging: return scheme == .dark ? .mint : Color(red: 0, green: 0.41, blue: 0.30)
        case .discharging: return scheme == .dark ? .orange : Color(red: 0.68, green: 0.29, blue: 0)
        default: return .primary
        }
    }

    private var batterySymbol: String {
        let level = Int((battery?.percentage ?? 0) / 25 + 0.5) * 25
        return "battery.\(level)percent"
    }

    private var powerFlow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: batterySymbol).foregroundStyle(accent).accessibilityHidden(true)
                if let percent = battery?.percentage { Text("\(Int(percent))%") }
                Text(battery?.state ?? "Chưa đọc được pin").foregroundStyle(secondaryText)
                Spacer()
                if let limit = battery?.adapterLimit, limit > 0 {
                    Text("Bộ sạc " + amount(limit, digits: 0))
                        .foregroundStyle(secondaryText)
                        .help("Công suất tối đa đã thỏa thuận với bộ sạc")
                }
            }
            .font(.system(size: 13, weight: .medium))
            .accessibilityElement(children: .combine)

            if let battery {
                PowerDiagram(battery: battery, batterySymbol: batterySymbol,
                             accent: accent, secondaryText: secondaryText)
            }
        }
    }

    private func part(_ title: String, _ watts: Double?) -> some View {
        let total = components?.chipPower ?? 0
        let ratio = total > 0 ? min(1, max(0, (watts ?? 0) / total)) : 0
        return HStack(spacing: 10) {
            Text(title).frame(width: 96, alignment: .leading)
            GeometryReader { geometry in
                Capsule().fill(.primary.opacity(0.10))
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.blue).frame(width: geometry.size.width * ratio)
                    }
            }
            .frame(height: 6)
            .opacity(watts == nil || total <= 0 ? 0 : 1)
            .accessibilityHidden(true)
            Text(amount(watts, digits: 2)).frame(width: 74, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var breakdown: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Chip và RAM", systemImage: "cpu")
                Spacer()
                Text(amount(components?.chipPower, digits: 2))
            }
            .fontWeight(.semibold)
            .accessibilityElement(children: .combine)
            .help("Các thanh bên dưới thể hiện tỷ lệ trong tổng công suất chip và RAM.")
            part("CPU", components?.cpuPower.flatMap { $0 > 0 ? $0 : nil })
            part("GPU", components?.gpuPower)
            part("RAM", components?.ramPower.flatMap { $0 > 0 ? $0 : nil })
            part("Neural Engine", components?.anePower)
            Divider()
            HStack {
                Label("Đèn nền màn hình", systemImage: "sun.max")
                Spacer()
                Text(amount(components?.displayPower, digits: 2))
            }
            .fontWeight(.medium)
            .accessibilityElement(children: .combine)
        }
    }

    private var note: String {
        if heat.cpuFromHistory && panel == .thermal {
            return "CPU dùng mẫu gần nhất ≤ 6 giây"
        }
        switch panel {
        case .thermal: return "Trạng thái nhiệt từ macOS"
        case .ram: return "Phân bổ RAM ước tính"
        case .power: break
        }
        if loading { return "Đang đo linh kiện…" }
        return components == nil ? "Chưa có số đo linh kiện" : "Công suất linh kiện ước tính"
    }

    var body: some View {
        VStack(spacing: 11) {
            Picker("Thông tin", selection: Binding(get: { panel }, set: select)) {
                ForEach(Panel.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
            }.pickerStyle(.segmented).labelsHidden()
            switch panel {
            case .power:
                powerFlow
                Divider()
                Trends(kind: .power, history: history)
                Divider()
                breakdown
            case .thermal:
                ThermalView(heat: heat, history: history)
            case .ram:
                MemoryView(memory: memory, history: history)
            }
            Divider()
            HStack {
                Menu {
                    Toggle("Hiện nhiệt độ CPU", isOn: Binding(get: { !hideTemperature }, set: { hideTemperature = !$0 }))
                    if !hideTemperature {
                        Picker("Nhiệt độ trên thanh menu", selection: $maximumCPU) {
                            Text("CPU trung bình").tag(false)
                            Text("CPU cao nhất").tag(true)
                        }
                    }
                    Toggle("Thu gọn khi cắm sạc", isOn: $compact)
                } label: {
                    Image(systemName: "gearshape")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Cài đặt thanh menu")
                Text(note)
                    .font(.system(size: 12)).foregroundStyle(secondaryText)
                Spacer()
                Button("Thoát") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .accessibilityLabel("Thoát Mac Power")
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(15)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

enum Panel: String, CaseIterable {
    case power = "Điện"
    case thermal = "Nhiệt"
    case ram = "RAM"
}
