import SwiftUI

/// Direction in Power, severity in status indicators, identity in component charts.
struct MonitorColors {
    let scheme: ColorScheme

    private var dark: Bool { scheme == .dark }
    private var red: Color {
        dark ? Color(red: 1, green: 0.47, blue: 0.47) : Color(red: 0.73, green: 0.10, blue: 0.18)
    }
    private var green: Color {
        dark ? Color(red: 0.31, green: 0.88, blue: 0.48) : Color(red: 0, green: 0.43, blue: 0.18)
    }
    private var orange: Color {
        dark ? Color(red: 1, green: 0.67, blue: 0.26) : Color(red: 0.65, green: 0.27, blue: 0)
    }
    private var amber: Color {
        dark ? Color(red: 1, green: 0.84, blue: 0.04) : Color(red: 0.54, green: 0.39, blue: 0)
    }
    var secondaryText: Color {
        dark ? Color(red: 0.69, green: 0.69, blue: 0.71) : Color(red: 0.38, green: 0.38, blue: 0.40)
    }

    // History keeps one series color. Only live readings change with wattage.
    var loadHistory: Color { red }

    func liveLoad(_ watts: Double?) -> Color {
        guard let watts, watts.isFinite, watts >= 0 else { return secondaryText }
        // Match the one-decimal display so a visible 40.0 W always uses the same color.
        let displayed = (watts * 10).rounded() / 10
        if displayed < 20 { return blue }
        if displayed < 40 { return amber }
        return red
    }

    func battery(_ flow: Battery.Flow) -> Color {
        switch flow {
        case .charging: green
        case .discharging: orange
        case .idle, .unknown: .primary
        }
    }

    func thermal(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: green
        case .fair: amber
        case .serious: orange
        case .critical: red
        @unknown default: secondaryText
        }
    }

    func pressure(_ pressure: Pressure?) -> Color {
        switch pressure {
        case .normal: green
        case .warning: orange
        case .critical: red
        case nil: secondaryText
        }
    }

    private var blue: Color {
        dark ? Color(red: 0.30, green: 0.72, blue: 1) : Color(red: 0, green: 0.36, blue: 0.75)
    }
    private var violet: Color {
        dark ? Color(red: 0.76, green: 0.59, blue: 1) : Color(red: 0.49, green: 0.22, blue: 0.76)
    }
    private var teal: Color {
        dark ? Color(red: 0.18, green: 0.83, blue: 0.80) : Color(red: 0, green: 0.42, blue: 0.42)
    }
    var devices: Color { violet }
    var cpu: Color { blue }
    var gpu: Color { violet }
    var ram: Color { teal }
    var cooling: Color { blue }
    var apps: Color { teal }
    var wired: Color { violet }
    var compressed: Color { blue }
    var available: Color { secondaryText.opacity(0.32) }

    // Distinct fill weights keep the stacked bands readable in grayscale.
    func areaOpacity(charging: Bool) -> Double {
        if dark { return charging ? 0.56 : 0.34 }
        return charging ? 0.20 : 0.42
    }
}
