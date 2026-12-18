import Foundation
import Testing
@testable import MacPower

@Test func ignoreSleepingClusterSentinels() {
    #expect(Temperatures.mean([4.633, 6.7, 68, 64, .nan, 190]) == 66)
    #expect(Temperatures.mean([4.633, 6.7, 0]) == nil)
    #expect(degrees(nil) == "—")
}

@Test func historyWindowsAndClockChanges() {
    var history = History()
    let start = Date(timeIntervalSince1970: 100)
    for second in stride(from: 0, through: 4000, by: 2) {
        history.append(Sample(time: start.addingTimeInterval(Double(second)), battery: -8))
    }
    #expect(history.samples.count == 1801)
    #expect(history.recent(1).count == 31)
    #expect(history.recent(5).count == 151)
    #expect(history.recent(15).count == 451)
    #expect(history.recent(60).first?.battery == -8)
    history.append(Sample(time: start.addingTimeInterval(4000.2), battery: 7))
    #expect(history.samples.count <= 1801)
    #expect(history.samples.last?.battery == 7)
    history.append(Sample(time: start.addingTimeInterval(9000)))
    #expect(history.samples.count == 1)
    history.append(Sample(time: start))
    #expect(history.samples.first?.time == start && history.samples.count == 1)
}

@Test func memoryAccountingAndPressure() {
    let memory = Memory(total: 32, apps: 15, wired: 5, compressed: 6, swap: 3, pressure: .normal)
    #expect(memory.used == 26)
    #expect(memory.available == 6)
    #expect(Memory(total: 32).available == nil)
    #expect(Pressure(rawValue: 1) == .normal)
    #expect(Pressure(rawValue: 2) == .warning)
    #expect(Pressure(rawValue: 4) == .critical)
    #expect(Pressure(rawValue: 0) == nil)
}

@MainActor @Test func menuTemperatureAndCompactFallback() throws {
    let power = try #require(Battery(["ExternalConnected": true], sensors: Sensors(inputWatts: 62, systemWatts: 20)))
    let standard = MenuReading(power, cores: CPUReadings(performance: [56.2]))
    let compact = MenuReading(power, cores: CPUReadings(performance: [56.2]), compact: true)
    #expect(standard.description == "Input 62.0 W · System 20.0 W · CPU average 56°C")
    let small = compact.image(scheme: .dark, thermal: .nominal)
    let large = standard.image(scheme: .dark, thermal: .nominal)
    #expect(small.size.width < large.size.width)
    let battery = try #require(Battery(["ExternalConnected": false], sensors: Sensors(systemWatts: 12)))
    #expect(MenuReading(battery, cores: CPUReadings(performance: [55]), compact: true).description == "System 12.0 W · CPU average 55°C")
}

@Test func sleepingCPUDoesNotInventOrProlongHistory() {
    var history = History()
    let now = Date()
    history.append(Sample(time: now, cores: CPUReadings(performance: [62, 60])))
    history.append(Sample(time: now.addingTimeInterval(2)))
    #expect(history.recentCPU(at: now.addingTimeInterval(6))?.average == 61)
    #expect(history.samples.last?.cpu == nil)
    #expect(history.recentCPU(at: now.addingTimeInterval(7)) == nil)
}

@Test func perSensorAverageAndMaximum() {
    let cores = CPUReadings(performance: [70, 80, 6.7], efficiency: [45, 4.633, .nan, 199])
    #expect(cores.performance == 75)
    #expect(cores.efficiency == 45)
    #expect(cores.average == 65)
    #expect(cores.maximum == 80)
    #expect(MenuReading(nil, cores: cores).cpu == 65)
    let hottest = MenuReading(nil, cores: cores, useMaximum: true)
    #expect(hottest.cpu == 80)
    #expect(hottest.description.contains("Hottest CPU sensor 80°C"))
}

@Test func sleepingClusterDoesNotSkewMaximumOrAverage() {
    let partial = CPUReadings(performance: [6.7, 4.633], efficiency: [56, 60])
    #expect(partial.performance == nil)
    #expect(partial.efficiency == 58)
    #expect(partial.average == 58 && partial.maximum == 60)
    let unavailable = CPUReadings(performance: [0], efficiency: [.nan])
    #expect(unavailable.average == nil && unavailable.maximum == nil)
}

@Test func englishMonitorLabels() {
    #expect(Panel.allCases.map(\.rawValue) == ["Power", "Thermals", "Memory"])
    #expect(Temperatures(state: .nominal).status == "Normal")
    #expect(Pressure.warning.title == "High")
    #expect(Pressure.critical.title == "Critical")
}

@Test func monitorColorsKeepDirectionAndSeverityConsistent() {
    for colors in [MonitorColors(scheme: .light), MonitorColors(scheme: .dark)] {
        #expect(colors.battery(.charging) == colors.pressure(.normal))
        #expect(colors.battery(.discharging) == colors.pressure(.warning))
        #expect(colors.loadHistory != colors.battery(.charging))
        #expect(colors.loadHistory != colors.battery(.discharging))
        #expect(colors.battery(.idle) == colors.battery(.unknown))
        #expect(colors.battery(.idle) != colors.battery(.charging))
        #expect(colors.thermal(.nominal) == colors.pressure(.normal))
        #expect(colors.thermal(.fair) != colors.thermal(.serious))
        #expect(colors.thermal(.serious) == colors.pressure(.warning))
        #expect(colors.thermal(.critical) == colors.pressure(.critical))
        #expect(colors.pressure(nil) != colors.pressure(.normal))
        #expect(colors.areaOpacity(charging: true) != colors.areaOpacity(charging: false))
    }
}

@Test func liveSystemColorFollowsDisplayedWatts() {
    for colors in [MonitorColors(scheme: .light), MonitorColors(scheme: .dark)] {
        let low = colors.liveLoad(18)
        let medium = colors.liveLoad(20)
        let high = colors.liveLoad(40)
        #expect(low != medium && low != high && medium != high)
        #expect(low != colors.loadHistory)
        #expect(high == colors.loadHistory)
        #expect(colors.liveLoad(19.94) == low)
        #expect(colors.liveLoad(19.96) == medium)
        #expect(colors.liveLoad(39.94) == medium)
        #expect(colors.liveLoad(39.96) == high)
        #expect(colors.liveLoad(55) == high)
        #expect(colors.liveLoad(nil) == colors.secondaryText)
        #expect(colors.liveLoad(.nan) == colors.secondaryText)
    }
}
