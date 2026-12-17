import AppKit
import SwiftUI

struct MenuReading {
    let input: Double?
    let load: Double?
    let connected: Bool
    let flow: Battery.Flow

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
        flow = battery?.flow ?? .unknown
        input = battery?.inputWatts
        load = battery?.systemWatts
    }

    var description: String {
        let label = useMaximum ? "Hottest CPU sensor" : "CPU average"
        let usage = "System " + amount(load) + (showCPU ? " · " + label + " " + degrees(cpu) : "")
        if !connected { return usage }
        let source = input == nil ? "Measuring input" : "Input " + amount(input)
        return source + " · " + usage
    }

    @MainActor func image(scheme: ColorScheme, thermal: ProcessInfo.ThermalState) -> NSImage {
        let colors = MonitorColors(scheme: scheme)
        let neutral: NSColor = scheme == .dark ? .white : .black
        var items: [(String, String, NSColor)] = []
        if connected {
            // The number is always adapter input. Its color describes battery direction.
            let tint = input == nil || flow == .idle || flow == .unknown ? neutral : NSColor(colors.battery(flow))
            items.append(("bolt.fill", input == nil ? "…" : amount(input), tint))
        }
        if !compact || !connected || input == nil {
            items.append(("laptopcomputer", amount(load), load == nil ? neutral : NSColor(colors.load)))
        }
        if showCPU {
            let tint = cpu == nil ? neutral : NSColor(colors.thermal(thermal))
            items.append(("thermometer.medium", degrees(cpu), tint))
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        // Reserve two integer digits so crossing 10 W won't shift other menu items.
        let standardWidth = NSAttributedString(string: "00.0 W", attributes: [.font: font]).size().width
        let groups = items.map { symbol, text, tint in
            // Keep the laptop screen hollow and the thermometer outline visible.
            let layers: [NSColor] = symbol == "laptopcomputer" ? [tint, .clear] : [tint]
            let palette = config.applying(.init(paletteColors: layers))
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(palette)
            let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: tint])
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
        image.isTemplate = false
        return image
    }
}
