import SwiftUI

struct Trends: View {
    enum Kind: String {
        case power = "Công suất (W)"
        case heat = "Nhiệt độ"
        case ram = "RAM đang dùng"
    }

    let kind: Kind
    let history: History
    @AppStorage("historyMinutes") private var minutes = 5
    @Environment(\.colorScheme) private var scheme
    @State private var cursor: Double?

    private struct Line {
        let name: String
        let color: Color
        let key: KeyPath<Sample, Double?>
    }

    private var lines: [Line] {
        let colors = PowerColors(scheme: scheme)
        return switch kind {
        case .power: [
            Line(name: "Vào", color: .secondary, key: \.input),
            Line(name: "Máy", color: colors.load, key: \.load),
            Line(name: "Nạp", color: colors.battery(.charging), key: \.charging),
            Line(name: "Xả", color: colors.battery(.discharging), key: \.discharging)
        ]
        case .heat: [Line(name: "CPU TB", color: .orange, key: \.cpu),
                     Line(name: "GPU", color: .purple, key: \.gpu)]
        case .ram: [Line(name: "RAM", color: .blue, key: \.used)]
        }
    }

    private var unit: String {
        switch kind {
        case .power: "W"
        case .heat: "°C"
        case .ram: "GB"
        }
    }

    private func summary(_ data: ArraySlice<Sample>) -> String {
        let key: KeyPath<Sample, Double?> = kind == .power ? \.load : kind == .heat ? \.cpu : \.used
        let values = data.compactMap { $0[keyPath: key] }
        guard let peak = values.max() else { return "Chưa có dữ liệu" }
        let label = kind == .power ? "Máy" : kind == .heat ? "CPU" : "RAM"
        return label + " trung bình " + amount(values.reduce(0, +) / Double(values.count), unit)
            + "   ·   Đỉnh " + amount(peak, unit)
    }

    var body: some View {
        let data = history.recent(minutes)
        let series = lines.filter { line in
            kind != .power || data.contains { $0[keyPath: line.key] != nil }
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
                Picker("Khoảng đo", selection: $minutes) {
                    ForEach([1, 5, 15, 60], id: \.self) { value in
                        Text(value == 60 ? "1 giờ" : "\(value) phút").tag(value)
                    }
                }.labelsHidden().controlSize(.small).fixedSize()
            }
            if data.count > 1 {
                chart(data, series, start, span, selected)
                    .frame(height: 64)
                HStack(spacing: 8) {
                    Text((selected?.time ?? start).formatted(.dateTime.hour().minute().second()))
                    Spacer(minLength: 0)
                    ForEach(series, id: \.name) { line in
                        if kind != .power || selected == nil || selected?[keyPath: line.key] != nil {
                            HStack(spacing: 4) {
                                Circle().fill(line.color).frame(width: 7, height: 7)
                                if let selected {
                                    let label = kind == .power ? line.name + " " : ""
                                    Text(label + amount(selected[keyPath: line.key], unit))
                                } else {
                                    Text(line.name)
                                }
                            }
                        }
                    }
                    if selected == nil { Spacer(minLength: 0); Text("Bây giờ") }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                if kind == .ram {
                    HStack(spacing: 5) {
                        Text("Áp lực")
                        Canvas { context, size in
                            for (sample, next) in zip(data, data.dropFirst()) {
                                guard let pressure = sample.pressure else { continue }
                                let elapsed = next.time.timeIntervalSince(sample.time)
                                let x = sample.time.timeIntervalSince(start) / span * size.width
                                let width = (elapsed > 5 ? 2 : elapsed) / span * size.width
                                let rect = CGRect(x: x, y: 0, width: width + 0.5, height: size.height)
                                context.fill(Path(rect), with: .color(pressure.color))
                            }
                        }.frame(height: 6).clipShape(Capsule())
                        Text((selected ?? data.last)?.pressure?.title ?? "—")
                    }.help("Áp lực bộ nhớ theo thời gian · Xanh bình thường, cam cao, đỏ rất cao.")
                }
                Text(summary(data)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            } else {
                Text("Đang lấy mẫu…").foregroundStyle(.secondary).frame(height: 106)
            }
        }
        .font(.system(size: 12))
        .help(kind == .power ? "Xanh ngọc trên 0 W là nạp pin. Cam dưới 0 W là xả pin. Rê chuột để xem từng thời điểm." :
                "Di chuột để xem số đo tại từng thời điểm.")
    }

    private func chart(_ data: ArraySlice<Sample>, _ series: [Line], _ start: Date,
                       _ span: Double, _ selected: Sample?) -> some View {
        let values = series.flatMap { line in data.compactMap { $0[keyPath: line.key] } }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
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
            .font(.system(size: 10)).foregroundStyle(.secondary)
            plot(data, series, start, span, selected, lower, upper)
        }
    }

    private func plot(_ data: ArraySlice<Sample>, _ series: [Line], _ start: Date,
                      _ span: Double, _ selected: Sample?, _ lower: Double, _ upper: Double) -> some View {
        GeometryReader { geometry in
            Canvas { context, size in
                func x(_ sample: Sample) -> CGFloat {
                    3 + sample.time.timeIntervalSince(start) / span * max(0, size.width - 6)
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
                let focus = selected ?? data.last
                if let selected {
                    rule(CGPoint(x: x(selected), y: 0), CGPoint(x: x(selected), y: size.height), 0.45)
                }
                for line in series {
                    var path = Path()
                    var previous: Date?
                    for sample in data {
                        guard let value = sample[keyPath: line.key] else { previous = nil; continue }
                        let point = CGPoint(x: x(sample), y: y(value))
                        if let previous, sample.time.timeIntervalSince(previous) <= 5 {
                            path.addLine(to: point)
                        } else {
                            path.move(to: point)
                            // A one-sample segment should remain visible after the next tick.
                            if kind == .power {
                                let dot = CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)
                                context.fill(Path(ellipseIn: dot), with: .color(line.color))
                            }
                        }
                        previous = sample.time
                    }
                    context.stroke(path, with: .color(line.color), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
                    if let focus, let value = focus[keyPath: line.key] {
                        let dot = CGRect(x: x(focus) - 3, y: y(value) - 3, width: 6, height: 6)
                        context.fill(Path(ellipseIn: dot), with: .color(line.color))
                    }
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
