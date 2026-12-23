import SwiftUI

struct Trends: View {
    enum Kind: String {
        case power = "Power (W)"
        case heat = "Temperature"
        case ram = "Memory usage"
    }

    let kind: Kind
    let history: History
    let colors: MonitorColors
    @AppStorage("historyMinutes") private var minutes = 5
    @State private var cursor: Double?

    private struct Series {
        let name: String
        let color: Color
        let key: KeyPath<Sample, Double?>
        var style: TrendStyle = .line
        var runs: [[TrendPoint]] = []
    }

    private var layers: [Series] {
        switch kind {
        case .power: [
            Series(name: "Mac", color: colors.loadHistory, key: \.load, style: .area),
            Series(name: "Charge", color: colors.battery(.charging), key: \.charging, style: .charging),
            Series(name: "Drain", color: colors.battery(.discharging), key: \.discharging, style: .area),
            Series(name: "Input", color: .primary, key: \.input, style: .dashed),
            // Drawn inside the Mac area because system load already includes it.
            Series(name: "USB", color: colors.devices, key: \.devices)
        ]
        case .heat: [
            Series(name: "CPU avg.", color: colors.cpu, key: \.cpu),
            Series(name: "GPU", color: colors.gpu, key: \.gpu, style: .dashed)
        ]
        case .ram: [Series(name: "RAM", color: colors.ram, key: \.used)]
        }
    }

    private var unit: String {
        switch kind {
        case .power: "W"
        case .heat: "°C"
        case .ram: "GB"
        }
    }

    private func clock(_ time: Date) -> String {
        time.formatted(.dateTime.hour().minute().second().locale(Locale(identifier: "en_GB")))
    }

    private func summary(_ data: ArraySlice<Sample>) -> String {
        let key: KeyPath<Sample, Double?> = kind == .power ? \.load : kind == .heat ? \.cpu : \.used
        let values = data.compactMap { $0[keyPath: key] }
        guard let peak = values.max() else { return "No data yet" }
        let label = kind == .power ? "System" : kind == .heat ? "CPU" : "RAM"
        return label + " average " + amount(values.reduce(0, +) / Double(values.count), unit)
            + "   ·   Peak " + amount(peak, unit)
    }

    var body: some View {
        let data = history.recent(minutes)
        let series = layers.compactMap { layer -> Series? in
            var trace = layer
            trace.runs = layer.style.runs(in: data, key: layer.key)
            return kind == .power && trace.runs.isEmpty ? nil : trace
        }
        let end = data.last?.time ?? Date()
        // Keep short charging sessions in proportion even with a partial history.
        let duration = end.timeIntervalSince(data.first?.time ?? end)
        let span = max(2, kind == .power ? Double(minutes) * 60 : duration)
        let start = end.addingTimeInterval(-span)
        let selected = cursor.flatMap { position -> Sample? in
            let target = start.addingTimeInterval(position * span)
            let found = data.min { abs($0.time.timeIntervalSince(target)) < abs($1.time.timeIntervalSince(target)) }
            guard let found, abs(found.time.timeIntervalSince(target)) <= 3 else { return nil }
            return found
        }
        VStack(spacing: 7) {
            HStack {
                Text(kind.rawValue).fontWeight(.semibold)
                Spacer()
                Picker("Time range", selection: $minutes) {
                    ForEach([1, 5, 15, 60], id: \.self) { value in
                        Text(value == 60 ? "1 hour" : "\(value) min").tag(value)
                    }
                }.labelsHidden().controlSize(.small).fixedSize()
            }
            if data.count > 1 {
                chart(data, series, start, span, selected)
                    .frame(height: kind == .power ? 92 : 64)
                // A hovered sample needs the whole row for its readings. Its time replaces the summary.
                HStack(spacing: 8) {
                    if selected == nil {
                        Text(clock(start))
                        Spacer(minLength: 0)
                    }
                    ForEach(series, id: \.name) { line in
                        if kind != .power || selected == nil || selected?[keyPath: line.key] != nil {
                            HStack(spacing: 4) {
                                if line.style == .dashed {
                                    HStack(spacing: 2) {
                                        Capsule().frame(width: 5, height: 2)
                                        Capsule().frame(width: 5, height: 2)
                                    }.foregroundStyle(line.color)
                                } else if line.style == .charging || line.key == \.discharging {
                                    Image(systemName: line.style == .charging ? "plus" : "minus")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(line.color).accessibilityHidden(true)
                                } else if kind == .power {
                                    RoundedRectangle(cornerRadius: line.style == .area ? 2 : 1).fill(line.color)
                                        .frame(width: 9, height: line.style == .area ? 9 : 2)
                                } else {
                                    Circle().fill(line.color).frame(width: 7, height: 7)
                                }
                                if let selected {
                                    // The power title carries the unit.
                                    Text(line.name + " " + amount(selected[keyPath: line.key], kind == .power ? "" : unit))
                                } else {
                                    Text(line.name)
                                }
                            }
                        }
                    }
                    if selected == nil { Spacer(minLength: 0); Text("Now") }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                if kind == .ram {
                    HStack(spacing: 5) {
                        Text("Pressure")
                        Canvas { context, size in
                            for (sample, next) in zip(data, data.dropFirst()) {
                                guard let pressure = sample.pressure else { continue }
                                let elapsed = next.time.timeIntervalSince(sample.time)
                                let x = sample.time.timeIntervalSince(start) / span * size.width
                                let width = (elapsed > 5 ? 2 : elapsed) / span * size.width
                                let rect = CGRect(x: x, y: 0, width: width + 0.5, height: size.height)
                                context.fill(Path(rect), with: .color(colors.pressure(pressure)))
                            }
                        }.frame(height: 6).clipShape(Capsule())
                        Text((selected ?? data.last)?.pressure?.title ?? "—")
                    }.help("Memory pressure over time. Green means normal, orange means high and red means critical.")
                }
                Text(selected.map { clock($0.time) } ?? summary(data)).foregroundStyle(colors.secondaryText).lineLimit(1).minimumScaleFactor(0.85)
            } else {
                Text("Collecting data…").foregroundStyle(colors.secondaryText).frame(height: kind == .power ? 134 : 106)
            }
        }
        .font(.system(size: 12))
        .help(kind == .power ? "Red shows system load. The green band above it shows charging power. Orange below zero shows battery drain. The dashed line shows input power. The blue line shows power to USB devices, which is part of system load." :
                "Hover over the chart to see readings at a specific time.")
    }

    private func chart(_ data: ArraySlice<Sample>, _ series: [Series], _ start: Date,
                       _ span: Double, _ selected: Sample?) -> some View {
        let edges = series.lazy.flatMap(\.runs).flatMap { $0 }.map(\.edge)
        let minimum = edges.min() ?? 0
        let maximum = edges.max() ?? 1
        let step: Double = kind == .ram ? 1 : 5
        let lower = kind == .power ? min(0, floor(minimum / step) * step)
                                   : max(0, floor(minimum / step) * step - step)
        let upper = max(lower + step, ceil(maximum / step) * step + (kind == .power ? 0 : step))
        return HStack(spacing: 7) {
            VStack(alignment: .trailing) {
                Text(String(format: "%.0f", upper))
                Spacer()
                if kind != .power {
                    Text(unit)
                    Spacer()
                }
                Text(String(format: "%.0f", lower))
            }
            .overlay(alignment: .trailing) {
                if kind == .power, lower < 0, upper > 0 {
                    GeometryReader { axis in
                        let zero = 4 + upper / (upper - lower) * (axis.size.height - 8)
                        if zero > 13 && zero < axis.size.height - 13 {
                            Text("0").frame(maxWidth: .infinity, alignment: .trailing)
                                .offset(y: zero - 6)
                        }
                    }
                }
            }
            .font(.system(size: 10)).foregroundStyle(colors.secondaryText)
            plot(series, start, span, selected, data.last, lower, upper)
        }
    }

    private func plot(_ traces: [Series], _ start: Date, _ span: Double,
                      _ selected: Sample?, _ latest: Sample?, _ lower: Double, _ upper: Double) -> some View {
        GeometryReader { geometry in
            Canvas { context, size in
                func x(_ time: Date) -> CGFloat {
                    3 + time.timeIntervalSince(start) / span * max(0, size.width - 6)
                }
                func y(_ value: Double) -> CGFloat {
                    4 + (upper - value) / (upper - lower) * (size.height - 8)
                }
                func rule(_ a: CGPoint, _ b: CGPoint, _ opacity: Double) {
                    var path = Path()
                    path.move(to: a)
                    path.addLine(to: b)
                    context.stroke(path, with: .color(.primary.opacity(opacity)), lineWidth: 1)
                }
                for value in Set([lower, upper, (upper + lower) / 2, 0]) where value >= lower {
                    rule(CGPoint(x: 0, y: y(value)), CGPoint(x: size.width, y: y(value)), value == 0 ? 0.40 : 0.09)
                }
                for series in traces {
                    let dashed = series.style == .dashed
                    let stroke = StrokeStyle(lineWidth: dashed ? 1.6 : 1.5, lineJoin: .round,
                                             dash: dashed ? [5, 3] : [])
                    for run in series.runs {
                        guard let first = run.first else { continue }
                        var path = Path()
                        path.move(to: CGPoint(x: x(first.time), y: y(first.edge)))
                        for point in run.dropFirst() {
                            path.addLine(to: CGPoint(x: x(point.time), y: y(point.edge)))
                        }
                        if first.base != nil {
                            var area = path
                            for point in run.reversed() {
                                if let base = point.base {
                                    area.addLine(to: CGPoint(x: x(point.time), y: y(base)))
                                }
                            }
                            area.closeSubpath()
                            let opacity = colors.areaOpacity(charging: series.style == .charging)
                            context.fill(area, with: .color(series.color.opacity(opacity)))
                        }
                        context.stroke(path, with: .color(series.color), style: stroke)
                        if run.count == 1 {
                            let dot = CGRect(x: x(first.time) - 1.5, y: y(first.edge) - 1.5, width: 3, height: 3)
                            context.fill(Path(ellipseIn: dot), with: .color(series.color))
                        }
                    }
                    if kind != .power, let focus = selected ?? latest, let value = focus[keyPath: series.key] {
                        let dot = CGRect(x: x(focus.time) - 3, y: y(value) - 3, width: 6, height: 6)
                        context.fill(Path(ellipseIn: dot), with: .color(series.color))
                    }
                }
                if let selected {
                    let position = x(selected.time)
                    rule(CGPoint(x: position, y: 0), CGPoint(x: position, y: size.height), 0.8)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): cursor = min(1, max(0, (location.x - 3) / max(1, geometry.size.width - 6)))
                case .ended: cursor = nil
                }
            }
        }
    }
}
