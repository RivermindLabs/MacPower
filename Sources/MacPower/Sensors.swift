import Foundation
import IOKit

// AppleSMC user client, read-only. Check both the key format and the reply
// before trusting a measurement. Missing keys fall back to AppleSmartBattery.
private struct SMCMessage {
    var key: UInt32 = 0
    var version: (UInt32, UInt32) = (0, 0)
    var limits: (UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0)
    var size: UInt32 = 0
    var type: UInt32 = 0
    var attributes: UInt32 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var command: UInt8 = 0
    var index: UInt32 = 0
    var payload: (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0, 0, 0, 0)
}

struct Sensors {
    var inputWatts: Double?
    var inputAmps: Double?
    var inputVolts: Double?
    var systemWatts: Double?
    var batteryAmps: Double?
    var batteryVolts: Double?
    var deviceWatts: Double?

    func coversMenuAndHistory(connected: Bool) -> Bool {
        guard (systemWatts ?? 0) > 0, batteryAmps != nil, batteryVolts != nil else { return false }
        return !connected || (inputWatts != nil && (inputVolts ?? 0) > 1)
    }
}

final class SensorReader {
    private var connection: io_connect_t = 0
    private var metadata: [UInt32: SMCMessage] = [:]

    deinit { close() }

    private func close() {
        if connection != 0 { IOServiceClose(connection) }
        connection = 0
        metadata.removeAll()
    }

    private func connect() -> Bool {
        if connection != 0 { return true }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(service) }
        return IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS
    }

    private func send(_ request: SMCMessage) -> SMCMessage? {
        var input = request
        var output = SMCMessage()
        let size = MemoryLayout<SMCMessage>.size
        var received = size
        guard size == 80, connection != 0 else { return nil }
        guard IOConnectCallStructMethod(connection, 2, &input, size, &output, &received) == KERN_SUCCESS else {
            close()
            return nil
        }
        return received == size && output.result == 0 ? output : nil
    }

    private func code(_ name: String) -> UInt32 {
        name.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private func read(_ name: String, type: String, size: UInt32) -> UInt32? {
        var request = SMCMessage()
        request.key = code(name)
        if metadata[request.key] == nil {
            request.command = 9 // Read key information
            metadata[request.key] = send(request)
        }
        guard let info = metadata[request.key], info.type == code(type), info.size == size else { return nil }
        request.size = size
        request.command = 5 // Read value
        return send(request)?.payload.0
    }

    private func number(_ key: String, maximum: Double) -> Double? {
        guard let raw = read(key, type: "flt ", size: 4) else { return nil }
        let value = Double(Float(bitPattern: raw))
        return (0...maximum).contains(value) ? value : nil
    }

    func sample() -> Sensors {
        guard connect() else { return Sensors() }
        var values = Sensors()
        values.inputWatts = number("PDTR", maximum: 300)
        values.inputAmps = number("ID0R", maximum: 10)
        values.inputVolts = number("VD0R", maximum: 50)
        values.systemWatts = number("PSTR", maximum: 400)
        if let raw = read("B0AC", type: "si16", size: 2) {
            let amps = Double(Int16(truncatingIfNeeded: raw)) / 1000
            if abs(amps) < 30 { values.batteryAmps = amps }
        }
        if let raw = read("B0AV", type: "ui16", size: 2), (1000...30000).contains(raw) {
            values.batteryVolts = Double(raw) / 1000
        }
        // Output rail of each USB-C port. A port that takes power in reads zero.
        let ports = (1...4).compactMap { port -> Double? in
            guard let amps = number("D\(port)JI", maximum: 10) else { return nil }
            return amps > 0 ? number("D\(port)JV", maximum: 50).map { amps * $0 } : 0
        }
        if !ports.isEmpty { values.deviceWatts = ports.reduce(0, +) }
        return values
    }
}

extension SensorReader {
    // SMC key meanings vary across generations. Only use the validated M2 map.
    func temperatures(details: Bool = true) -> Temperatures {
        var result = Temperatures()
        guard connect() else { return result }
        if details {
            result.fan0 = number("F0Ac", maximum: 12000)
            result.fan1 = number("F1Ac", maximum: 12000)
        }
        guard Temperatures.chip.hasPrefix("Apple M2") else { return result }
        func values(_ keys: [String]) -> [Double] {
            keys.compactMap { number($0, maximum: 125) }
        }
        result.cores = CPUReadings(
            performance: values(["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j"]),
            efficiency: values(["Tp1h", "Tp1t", "Tp1p", "Tp1l"])
        )
        result.gpu = Temperatures.mean(values(["Tg0f", "Tg0j"]))
        guard details else { return result }
        result.battery = Temperatures.mean(values(["TB0T"]))
        result.storage = Temperatures.mean(values(["TH0x"]))
        return result
    }
}
