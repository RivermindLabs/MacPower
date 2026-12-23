import Foundation

struct CPUReadings {
    let average: Double?
    let maximum: Double?
    let performance: Double?
    let efficiency: Double?

    init(performance: [Double] = [], efficiency: [Double] = []) {
        let all = performance + efficiency
        // Weight each valid sensor equally, even when one cluster is asleep.
        average = Temperatures.mean(all)
        maximum = all.filter(Temperatures.isValid).max()
        self.performance = Temperatures.mean(performance)
        self.efficiency = Temperatures.mean(efficiency)
    }
}

struct Temperatures {
    var cores = CPUReadings()
    var cpu: Double? { cores.average }
    var cpuFromHistory = false
    var gpu: Double?
    var battery: Double?
    var storage: Double?
    var fan0: Double?
    var fan1: Double?
    var state = ProcessInfo.processInfo.thermalState

    static let chip: String = {
        var name = [CChar](repeating: 0, count: 128)
        var count = name.count
        guard sysctlbyname("machdep.cpu.brand_string", &name, &count, nil, 0) == 0 else { return "Mac" }
        return String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }()
}

enum Pressure: Int {
    case normal = 1, warning = 2, critical = 4
}

struct Memory {
    // Values in GiB, matching the binary scale used by Activity Monitor.
    var total: Double
    var apps: Double?
    var wired: Double?
    var compressed: Double?
    var swap: Double?
    var pressure: Pressure?

    var used: Double? {
        guard let apps, let wired, let compressed else { return nil }
        return apps + wired + compressed
    }

    var available: Double? { used.map { max(0, total - $0) } }

    static func read() -> Self {
        let unit = 1_073_741_824.0
        var result = Self(total: Double(ProcessInfo.processInfo.physicalMemory) / unit)
        var level: Int32 = 0
        var size = MemoryLayout.size(ofValue: level)
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            result.pressure = Pressure(rawValue: Int(level))
        }
        var swap = xsw_usage()
        size = MemoryLayout.size(ofValue: swap)
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 {
            result.swap = Double(swap.xsu_used) / unit
        }
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return result }
        let page = Double(getpagesize()) / unit
        result.apps = max(0, Double(stats.internal_page_count) - Double(stats.purgeable_count)) * page
        result.wired = Double(stats.wire_count) * page
        result.compressed = Double(stats.compressor_page_count) * page
        return result
    }
}

struct Sample {
    let time: Date
    var input: Double?
    var load: Double?
    var battery: Double?
    var devices: Double?
    // A missing value breaks the path at idle, gaps and changes of direction.
    var charging: Double? { Battery.Flow(watts: battery) == .charging ? battery : nil }
    var discharging: Double? { Battery.Flow(watts: battery) == .discharging ? battery : nil }
    var cores = CPUReadings()
    var cpu: Double? { cores.average }
    var gpu: Double?
    var used: Double?
    var pressure: Pressure?
}

struct History {
    private(set) var samples: [Sample] = []

    mutating func append(_ sample: Sample) {
        if let last = samples.last, sample.time < last.time { samples.removeAll() }
        if let last = samples.last, sample.time.timeIntervalSince(last.time) < 1 {
            samples.removeLast()
        }
        samples.append(sample)
        let cutoff = sample.time.addingTimeInterval(-3600)
        samples.removeFirst(samples.prefix { $0.time < cutoff }.count)
    }

    // A sleeping CPU may briefly have no valid readings. Preserve the gap in
    // the plot and only use a recent sample for the numeric display.
    func recentCPU(at time: Date) -> CPUReadings? {
        for sample in samples.reversed() {
            guard (0...6).contains(time.timeIntervalSince(sample.time)) else { break }
            if sample.cpu != nil { return sample.cores }
        }
        return nil
    }

    func recent(_ minutes: Int) -> ArraySlice<Sample> {
        guard let end = samples.last?.time else { return [] }
        let cutoff = end.addingTimeInterval(-Double(minutes * 60))
        return samples.drop { $0.time < cutoff }
    }
}

func degrees(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%.0f°C", value)
}

extension Temperatures {
    static func isValid(_ value: Double) -> Bool {
        // Sleeping M2 clusters can return repeated 4.633 and 6.700 sentinels.
        (10...125).contains(value)
    }

    static func mean(_ readings: [Double]) -> Double? {
        let valid = readings.filter(isValid)
        return valid.isEmpty ? nil : valid.reduce(0, +) / Double(valid.count)
    }
}
