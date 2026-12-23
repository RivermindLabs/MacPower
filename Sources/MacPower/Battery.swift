import Foundation
import IOKit

struct Battery {
    let external: Bool
    let batteryVolts: Double?
    let full: Bool
    let percentage: Double?
    let inputAmps: Double?
    let inputVolts: Double?
    let inputWatts: Double?
    let adapterLimit: Double?
    let batteryAmps: Double?
    let batteryWatts: Double?
    // Power used by the Mac itself, without what it passes on to USB devices.
    let systemWatts: Double?
    // Power the Mac supplies to devices on its USB-C ports. Missing while no device draws power.
    let deviceWatts: Double?

    static func read(_ reader: SensorReader, details: Bool = true) -> Battery? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        let sensors = reader.sample()
        // The menu and history only need the live rails and connection flag.
        // Keep the full registry fallback if any rail is missing.
        if !details,
           let connected = IORegistryEntryCreateCFProperty(service, "ExternalConnected" as CFString,
                                                           kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool,
           sensors.coversMenuAndHistory(connected: connected) {
            return Battery(["ExternalConnected": connected], sensors: sensors)
        }

        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let data = properties?.takeRetainedValue() as? [String: Any] else { return nil }
        return Battery(data, sensors: sensors)
    }

    init?(_ data: [String: Any], sensors: Sensors = Sensors()) {
        guard let external = data["ExternalConnected"] as? Bool else { return nil }
        self.external = external
        full = data["FullyCharged"] as? Bool ?? false

        let telemetry = data["PowerTelemetryData"] as? [String: Any] ?? [:]
        let adapter = data["AdapterDetails"] as? [String: Any] ?? [:]

        func value(_ dictionary: [String: Any], _ key: String, scaledBy scale: Double = 1) -> Double? {
            (dictionary[key] as? NSNumber).map { $0.doubleValue / scale }
        }

        let capacity = value(data, "CurrentCapacity")
        let maximum = value(data, "MaxCapacity")
        if let capacity, let maximum, maximum > 0, (0...maximum).contains(capacity) {
            percentage = (capacity / maximum * 100).rounded()
        } else {
            percentage = nil
        }

        adapterLimit = external ? value(adapter, "Watts") : nil
        // During connection changes the battery registry can still show the
        // previous sample. Prefer the live DC rail and never use the USB limit.
        let registryVolts = value(telemetry, "SystemVoltageIn", scaledBy: 1000)
        let registryActive = (registryVolts ?? 0) > 1
        let registryAmps = registryActive ? value(telemetry, "SystemCurrentIn", scaledBy: 1000) : nil
        let railActive = (sensors.inputVolts ?? 0) > 1
        if external {
            inputVolts = railActive ? sensors.inputVolts : registryVolts.flatMap { $0 > 1 ? $0 : nil }
            inputAmps = railActive ? sensors.inputAmps ?? registryAmps : registryAmps
            if let power = sensors.inputWatts, power >= 0.05 || railActive {
                inputWatts = power
            } else if railActive, let volts = sensors.inputVolts, let amps = sensors.inputAmps {
                inputWatts = volts * amps
            } else if registryActive, let power = value(telemetry, "SystemPowerIn", scaledBy: 1000) {
                inputWatts = power
            } else if let volts = inputVolts, let amps = inputAmps {
                inputWatts = volts * amps
            } else {
                inputWatts = nil
            }
        } else {
            inputAmps = nil
            inputVolts = nil
            inputWatts = nil
        }

        // Battery current is signed. The registry can expose negative values as unsigned words.
        let rawAmps = (data["InstantAmperage"] ?? data["Amperage"]) as? NSNumber
        let measuredAmps = sensors.batteryAmps ?? rawAmps.map { Double($0.int64Value) / 1000 }
        // A current reading can lag behind the disconnect flag by one sample.
        let amps = measuredAmps.flatMap { external || $0 <= 0 ? $0 : nil }
        let volts = sensors.batteryVolts ?? value(data, "Voltage", scaledBy: 1000)
        batteryVolts = volts
        batteryAmps = amps
        if let amps, let volts, volts > 0 {
            batteryWatts = amps * volts
        } else {
            batteryWatts = nil
        }

        // The registry lists one entry per supplying port, but can lag a minute behind the rails.
        let ports = data["PowerOutDetails"] as? [[String: Any]] ?? []
        let supplied = sensors.deviceWatts ?? ports.compactMap { value($0, "Watts", scaledBy: 1000) }
            .filter { (0...240).contains($0) }.reduce(0, +)
        let devices = supplied >= 0.05 ? supplied : nil
        deviceWatts = devices

        let load: Double?
        if let total = sensors.systemWatts, total > 0 {
            load = total
        } else if external, let total = value(telemetry, "SystemLoad", scaledBy: 1000), total > 0 {
            load = total
        } else if !external, let watts = batteryWatts, watts <= 0 {
            load = -watts
        } else {
            load = nil
        }
        // Every load reading counts the USB output, which the same sensor pass measures.
        systemWatts = load.map { max(0, $0 - (devices ?? 0)) }
    }

    enum Flow {
        case charging, discharging, idle, unknown

        init(watts: Double?) {
            guard let watts, watts.isFinite else { self = .unknown; return }
            if watts > 0.05 { self = .charging }
            else if watts < -0.05 { self = .discharging }
            else { self = .idle }
        }
    }

    var flow: Flow { Flow(watts: batteryWatts) }

    var state: String {
        if !external { return "On battery" }
        switch flow {
        case .charging: return "Charging"
        case .discharging: return "Discharging"
        case .idle: return full ? "Fully charged" : "Charging paused"
        case .unknown: return "Plugged in"
        }
    }
}
