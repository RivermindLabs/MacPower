import Foundation

/// Keep the measured value separate from its position in a stack.
struct TrendPoint {
    let time: Date
    let edge: Double
    let base: Double?
}

enum TrendStyle {
    case line, dashed, area, devices, charging

    func runs(in samples: ArraySlice<Sample>, key: KeyPath<Sample, Double?>) -> [[TrendPoint]] {
        var result: [[TrendPoint]] = []
        var previous: Date?
        for sample in samples {
            guard let value = sample[keyPath: key], value.isFinite else {
                previous = nil
                continue
            }
            let base: Double?
            switch self {
            case .line, .dashed: base = nil
            case .area: base = 0
            case .devices, .charging:
                // Without simultaneous system load the stack height is unknown.
                guard let load = sample.load, load.isFinite else {
                    previous = nil
                    continue
                }
                base = self == .charging ? load + (sample.devices ?? 0) : load
            }

            if previous.map({ sample.time.timeIntervalSince($0) > 5 }) ?? true {
                result.append([])
            }
            result[result.count - 1].append(TrendPoint(time: sample.time, edge: (base ?? 0) + value, base: base))
            previous = sample.time
        }
        return result
    }
}
