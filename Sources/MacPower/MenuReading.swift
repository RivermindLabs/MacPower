import AppKit

// A single template keeps both symbols and numbers legible when selected
// and allows the system to tint them for the current menu bar background.
struct MenuReading {
    let input: Double?
    let load: Double?
    let connected: Bool

    let cpu: Double?
    let useMaximum: Bool
    let compact: Bool
    let showCPU: Bool

    init(_ battery: Battery?, cores: CPUReadings = CPUReadings(), useMaximum: Bool = false,
         compact: Bool = false, showPlaceholder: Bool = false) {
        self.useMaximum = useMaximum
        cpu = useMaximum ? cores.maximum : cores.average
        showCPU = cpu != nil || showPlaceholder
        self.compact = compact
        connected = battery?.external == true
        input = battery?.inputWatts
        load = battery?.systemWatts
    }

    var description: String {
        let label = useMaximum ? "CPU cao nhất" : "CPU trung bình"
        let usage = "Máy dùng " + amount(load) + (showCPU ? " · " + label + " " + degrees(cpu) : "")
        if !connected { return usage }
        let source = input == nil ? "Đang đo nguồn vào" : "Nguồn vào " + amount(input)
        return source + " · " + usage
    }

    @MainActor func image() -> NSImage {
        var items: [(String, String)] = []
        if connected { items.append(("bolt.fill", input == nil ? "…" : amount(input))) }
        if !compact || !connected || input == nil { items.append(("laptopcomputer", amount(load))) }
        if showCPU { items.append(("thermometer.medium", degrees(cpu))) }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        // Reserve two integer digits so crossing 10 W won't shift other menu items.
        let standardWidth = NSAttributedString(string: "00,0 W", attributes: [.font: font]).size().width
        let groups = items.map { symbol, text in
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
            let width = (icon?.size.width ?? 0) + 3 + ceil(max(symbol == "thermometer.medium" ? 31 : standardWidth, label.size().width))
            return (icon: icon, label: label, width: width)
        }
        let gap: CGFloat = 10
        let width = groups.reduce(0) { $0 + $1.width } + gap * CGFloat(groups.count - 1)
        let image = NSImage(size: NSSize(width: width, height: 20), flipped: false) { rect in
            var x: CGFloat = 0
            for (icon, label, width) in groups {
                let iconSize = icon?.size ?? .zero
                icon?.draw(in: NSRect(x: x, y: round(rect.midY - iconSize.height / 2),
                                      width: iconSize.width, height: iconSize.height))
                let rightAlignedX = x + width - ceil(label.size().width)
                label.draw(at: NSPoint(x: rightAlignedX, y: round(rect.midY - label.size().height / 2)))
                x += width + gap
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
