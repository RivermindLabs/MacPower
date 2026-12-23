import SwiftUI

private let locale = Locale(identifier: "en_US")

func amount(_ value: Double?, _ unit: String = "W", digits: Int = 1) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.*f", locale: locale, digits, value) + (unit.isEmpty ? "" : " " + unit)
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

    private var colors: MonitorColors { MonitorColors(scheme: scheme) }

    private var batterySymbol: String {
        let level = Int((battery?.percentage ?? 0) / 25 + 0.5) * 25
        return "battery.\(level)percent"
    }

    private var powerFlow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: batterySymbol).foregroundStyle(colors.battery(battery?.flow ?? .unknown)).accessibilityHidden(true)
                if let percent = battery?.percentage { Text("\(Int(percent))%") }
                Text(battery?.state ?? "Battery unavailable").foregroundStyle(colors.secondaryText)
                Spacer()
                if let limit = battery?.adapterLimit, limit > 0 {
                    Text("Adapter limit " + amount(limit, digits: 0))
                        .foregroundStyle(colors.secondaryText)
                        .help("Maximum power negotiated with the adapter.")
                }
            }
            .font(.system(size: 13, weight: .medium))
            .accessibilityElement(children: .combine)

            if let battery {
                PowerDiagram(battery: battery, batterySymbol: batterySymbol, colors: colors)
            }
        }
    }

    private func part(_ title: String, _ watts: Double?, _ color: Color) -> some View {
        let total = components?.chipPower ?? 0
        let ratio = total > 0 ? min(1, max(0, (watts ?? 0) / total)) : 0
        return HStack(spacing: 10) {
            Text(title).frame(width: 96, alignment: .leading)
            GeometryReader { geometry in
                Capsule().fill(.primary.opacity(0.10))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: geometry.size.width * ratio)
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
                Label("Chip and RAM", systemImage: "cpu")
                Spacer()
                Text(amount(components?.chipPower, digits: 2))
            }
            .fontWeight(.semibold)
            .accessibilityElement(children: .combine)
            .help("Each bar shows a component’s share of total chip and RAM power.")
            part("CPU", components?.cpuPower.flatMap { $0 > 0 ? $0 : nil }, colors.cpu)
            part("GPU", components?.gpuPower, colors.gpu)
            part("RAM", components?.ramPower.flatMap { $0 > 0 ? $0 : nil }, colors.ram)
            part("Neural Engine", components?.anePower, colors.secondaryText)
            Divider()
            consumer("Display backlight", "sun.max", components?.displayPower)
            if let watts = battery?.deviceWatts {
                Divider()
                consumer("USB devices", "cable.connector", watts)
                    .help("Power supplied to devices on the USB-C ports, such as a charging phone. Included in System.")
            }
        }
    }

    private func consumer(_ title: String, _ symbol: String, _ watts: Double?) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text(amount(watts, digits: 2))
        }
        .fontWeight(.medium)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        if heat.cpuFromHistory && panel == .thermal {
            return "CPU reading up to 6 seconds old"
        }
        switch panel {
        case .thermal: return "Thermal status from macOS"
        case .ram: return "Estimated memory usage"
        case .power: break
        }
        if loading { return "Measuring component power…" }
        return components == nil ? "Component data unavailable" : "Estimated component power"
    }

    var body: some View {
        VStack(spacing: 11) {
            Picker("Monitor", selection: Binding(get: { panel }, set: select)) {
                ForEach(Panel.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
            }.pickerStyle(.segmented).labelsHidden()
            switch panel {
            case .power:
                powerFlow
                Divider()
                Trends(kind: .power, history: history, colors: colors)
                Divider()
                breakdown
            case .thermal:
                ThermalView(heat: heat, history: history, colors: colors)
            case .ram:
                MemoryView(memory: memory, history: history, colors: colors)
            }
            Divider()
            HStack {
                Menu {
                    Toggle("Show CPU Temperature", isOn: Binding(get: { !hideTemperature }, set: { hideTemperature = !$0 }))
                    if !hideTemperature {
                        Picker("Menu Bar Temperature", selection: $maximumCPU) {
                            Text("CPU Average").tag(false)
                            Text("Hottest CPU Sensor").tag(true)
                        }
                    }
                    Toggle("Compact View When Plugged In", isOn: $compact)
                } label: {
                    Image(systemName: "gearshape")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Menu bar settings")
                Text(note)
                    .font(.system(size: 12)).foregroundStyle(colors.secondaryText)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
                    .accessibilityLabel("Quit Mac Power")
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
    case power = "Power"
    case thermal = "Thermals"
    case ram = "Memory"
}
