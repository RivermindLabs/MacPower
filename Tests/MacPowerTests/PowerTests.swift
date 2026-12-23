import Foundation
import Testing
@testable import MacPower

private func fixture(connected: Bool = true, sensors: Sensors = Sensors()) throws -> Battery {
    let registry: [String: Any] = [
        "ExternalConnected": connected,
        "CurrentCapacity": 48,
        "MaxCapacity": 100,
        "AdapterDetails": ["Watts": 65],
        "InstantAmperage": NSNumber(value: UInt64(bitPattern: -2000)),
        "Voltage": 11000,
        "PowerTelemetryData": [
            "SystemCurrentIn": 1584, "SystemVoltageIn": 11925,
            "SystemPowerIn": 18902, "SystemLoad": 12574
        ]
    ]
    return try #require(Battery(registry, sensors: sensors))
}

@Test func registryFallback() throws {
    let reading = try fixture()
    #expect(reading.inputAmps == 1.584)
    #expect(reading.inputVolts == 11.925)
    #expect(reading.inputWatts == 18.902)
    #expect(reading.systemWatts == 12.574)
    #expect(reading.flow == .discharging)
    #expect(reading.percentage == 48)
}

@Test func connectionTransition() throws {
    let registry: [String: Any] = [
        "ExternalConnected": true, "AdapterDetails": ["Watts": 65],
        "PowerTelemetryData": ["SystemVoltageIn": 0, "SystemPowerIn": 0]
    ]
    let live = Sensors(inputWatts: 62.18, inputAmps: 3.236, inputVolts: 19.21,
                       systemWatts: 34.5, batteryAmps: 2.35, batteryVolts: 11.78)
    let reading = try #require(Battery(registry, sensors: live))
    #expect(reading.inputWatts == 62.18)
    #expect(reading.systemWatts == 34.5)
    #expect(reading.adapterLimit == 65)
    #expect(reading.flow == .charging)
    #expect(MenuReading(reading).description == "Input 62.2 W · System 34.5 W")
    #expect(Battery(registry)?.inputWatts == nil)
    #expect(Battery(registry, sensors: Sensors(inputAmps: 2, inputVolts: 20))?.inputWatts == 40)
}

@Test func unpluggedIgnoresOldInput() throws {
    let reading = try fixture(connected: false, sensors: Sensors(inputWatts: 60))
    #expect(reading.inputAmps == nil && reading.inputVolts == nil && reading.inputWatts == nil)
    #expect(reading.batteryAmps == -2 && reading.systemWatts == 22)
    #expect(MenuReading(reading).description == "System 22.0 W")
}

@Test func idleAndUnavailable() throws {
    let idle = try fixture(sensors: Sensors(batteryAmps: 0))
    #expect(idle.flow == .idle)
    #expect(Battery([:]) == nil)
    #expect(Battery(["ExternalConnected": true])?.flow == .unknown)
    #expect(amount(nil) == "—")
    #expect(amount(.nan) == "—")
}

@Test func usbDevicePowerSumsPorts() throws {
    #expect(try fixture().deviceWatts == nil)
    let ports: [[String: Any]] = [
        ["PortIndex": 1, "Watts": 14809, "Current": 2856, "AdapterVoltage": 5184],
        ["PortIndex": 2, "Watts": 2500],
        ["PortIndex": 3]
    ]
    let charging = try #require(Battery(["ExternalConnected": true, "PowerOutDetails": ports]))
    #expect(abs(try #require(charging.deviceWatts) - 17.309) < 0.0001)
    #expect(Battery(["ExternalConnected": false, "PowerOutDetails": [["Watts": 20]]])?.deviceWatts == nil)
    let live = Battery(["ExternalConnected": true, "PowerOutDetails": ports], sensors: Sensors(deviceWatts: 15))
    #expect(live?.deviceWatts == 15)
    #expect(Battery(["ExternalConnected": true], sensors: Sensors(deviceWatts: 0))?.deviceWatts == nil)
    #expect(amount(14.8, "") == "14.8")
}

@Test func usbDevicePowerIsSeparateFromSystem() throws {
    let charging = try fixture(sensors: Sensors(inputWatts: 60, systemWatts: 55, batteryAmps: 0.4,
                                                batteryVolts: 12.5, deviceWatts: 15))
    #expect(charging.systemWatts == 40 && charging.deviceWatts == 15)
    #expect(charging.sources == [.input] && charging.sinks == [.system, .devices, .battery])
    #expect(charging.share(.devices, of: charging.sinks) == 0.25)
    #expect(MenuReading(charging).description == "Input 60.0 W · System 40.0 W")
    let assisted = try fixture(sensors: Sensors(inputWatts: 60, systemWatts: 65, batteryAmps: -0.4,
                                                batteryVolts: 12.5, deviceWatts: 15))
    #expect(assisted.sources == [.input, .battery] && assisted.sinks == [.system, .devices])
    let unplugged = try fixture(connected: false, sensors: Sensors(deviceWatts: 10))
    #expect(unplugged.systemWatts == 12 && unplugged.sinks == [.system, .devices])
    #expect(try fixture(sensors: Sensors(deviceWatts: 5)).systemWatts == 7.574)
}

@Test func usbDevicePowerStacksBetweenSystemAndCharging() throws {
    let time = Date()
    let data = [
        Sample(time: time, load: 25, battery: 20, devices: 15),
        Sample(time: time.addingTimeInterval(2), load: 25, battery: 20),
        Sample(time: time.addingTimeInterval(4), battery: 20, devices: 15)
    ][...]
    let usb = TrendStyle.devices.runs(in: data, key: \.devices)
    #expect(usb.count == 1 && usb.first?.map(\.edge) == [40] && usb.first?.first?.base == 25)
    let charge = try #require(TrendStyle.charging.runs(in: data, key: \.charging).first)
    #expect(charge.map(\.base) == [40, 25] && charge.map(\.edge) == [60, 45])
}

@Test func componentDecoding() throws {
    let data = Data(#"{"cpu_power":4.5,"chip_power":9,"display_power":null,"ane_power":0}"#.utf8)
    let sample = try #require(Components.decode(data))
    #expect(sample.cpuPower == 4.5 && sample.chipPower == 9)
    #expect(sample.displayPower == nil && sample.anePower == 0)
    #expect(Components.decode(Data("invalid".utf8)) == nil)
}

@MainActor @Test func menuWidthStaysStable() throws {
    let low = try fixture(sensors: Sensors(inputWatts: 8, systemWatts: 5))
    let high = try fixture(sensors: Sensors(inputWatts: 62, systemWatts: 38))
    let dark = MenuReading(low).image(scheme: .dark, thermal: .nominal)
    let light = MenuReading(high).image(scheme: .light, thermal: .serious)
    #expect(dark.size == light.size)
    #expect(!dark.isTemplate && !light.isTemplate)
}

@Test func chargingComparesOutputs() throws {
    let reading = try fixture(sensors: Sensors(inputWatts: 62.1, systemWatts: 21.5,
                                               batteryAmps: 3.67, batteryVolts: 11.6))
    #expect(reading.sources == [.input] && reading.sinks == [.system, .battery])
    let share = try #require(reading.share(.battery, of: reading.sinks))
    #expect(abs(share - 42.572 / (21.5 + 42.572)) < 0.0001)
}

@Test func extraBatteryPowerComparesInputs() throws {
    let reading = try fixture(sensors: Sensors(inputWatts: 18, systemWatts: 26,
                                               batteryAmps: -0.75, batteryVolts: 12))
    #expect(reading.sources == [.input, .battery] && reading.sinks == [.system])
    let share = try #require(reading.share(.battery, of: reading.sources))
    #expect(abs(share - 1.0 / 3) < 0.0001)
}

@Test func singleSourceAndMissingReadings() throws {
    let unplugged = try fixture(connected: false)
    let idle = try fixture(sensors: Sensors(batteryAmps: 0))
    let missing = try #require(Battery(["ExternalConnected": true]))
    let partial = try #require(Battery(["ExternalConnected": true, "Voltage": 12000,
                                       "InstantAmperage": 2000]))
    #expect(unplugged.sources == [.battery] && unplugged.sinks == [.system])
    #expect(idle.sources == [.input] && idle.sinks == [.system])
    #expect(missing.sources == [.input] && missing.sinks == [.system])
    for reading in [unplugged, idle, missing, partial] {
        #expect(reading.share(.battery, of: reading.sources) == nil)
        #expect(reading.share(.battery, of: reading.sinks) == nil)
    }
}

@Test func menuFallsBackToRegistryWhenLivePowerIsIncomplete() {
    var sensors = Sensors(systemWatts: 17, batteryAmps: -1.5, batteryVolts: 11)
    #expect(sensors.coversMenuAndHistory(connected: false))
    #expect(!sensors.coversMenuAndHistory(connected: true))
    sensors.inputWatts = 0
    sensors.inputVolts = 0
    #expect(!sensors.coversMenuAndHistory(connected: true))
    sensors.inputWatts = 55
    sensors.inputVolts = 19
    #expect(sensors.coversMenuAndHistory(connected: true))
    sensors.batteryAmps = nil
    #expect(!sensors.coversMenuAndHistory(connected: true))
    sensors.batteryAmps = 0
    sensors.systemWatts = 0
    #expect(!sensors.coversMenuAndHistory(connected: false))
}

@Test func plugInKeepsEarlierDischargeSeparate() {
    var history = History()
    let start = Date(timeIntervalSince1970: 0)
    for i in 0...450 {
        let connected = i >= 445
        history.append(Sample(time: start.addingTimeInterval(Double(i * 2)),
                              input: connected ? 62 : nil, load: 29.9,
                              battery: connected ? 33.4 : -30))
    }
    let window = history.recent(15)
    #expect(window.compactMap(\.charging).count == 6)
    #expect(window.compactMap(\.discharging).count == 445)
    #expect(window.first { $0.charging != nil }?.time == start.addingTimeInterval(890))
    #expect(window.first?.charging == nil && window.first?.discharging == -30)
    #expect(window.last?.charging == 33.4 && window.last?.discharging == nil)
}

@Test func batteryChartIgnoresNoiseAndMissingSamples() {
    for watts: Double? in [nil, 0, 0.05, -0.05, .nan, .infinity] {
        let sample = Sample(time: Date(), battery: watts)
        #expect(sample.charging == nil && sample.discharging == nil)
    }
}

@Test func chartHandlesDisconnectLagAndBatteryAssist() throws {
    let stale = try fixture(connected: false, sensors: Sensors(batteryAmps: 2))
    #expect(stale.batteryWatts == nil && stale.flow == .unknown)
    let assist = try fixture(sensors: Sensors(inputWatts: 18, batteryAmps: -1))
    let sample = Sample(time: Date(), input: assist.inputWatts, battery: assist.batteryWatts)
    #expect(sample.charging == nil && sample.discharging == -11)
}

@Test func stackedPowerPreservesEachReading() throws {
    let time = Date()
    let data = [
        Sample(time: time, input: 62, load: 20, battery: 40),
        Sample(time: time.addingTimeInterval(2), input: 62, load: 35, battery: 25)
    ][...]
    let charge = try #require(TrendStyle.charging.runs(in: data, key: \.charging).first)
    #expect(charge.map(\.edge) == [60, 60])
    #expect(charge.map(\.base) == [20, 35])
    #expect(data.map(\.charging) == [40, 25])
    let input = try #require(TrendStyle.dashed.runs(in: data, key: \.input).first)
    #expect(input.map(\.edge) == [62, 62])
    #expect(input.allSatisfy { $0.base == nil })
}

@Test func areasBreakAtDirectionChangesMissingLoadAndSleep() {
    let time = Date()
    let data = [
        Sample(time: time, load: 20, battery: -21),
        Sample(time: time.addingTimeInterval(2), input: 60, load: 20, battery: 38),
        Sample(time: time.addingTimeInterval(4), input: 60, battery: 30),
        Sample(time: time.addingTimeInterval(6), input: 60, load: 25, battery: 33),
        Sample(time: time.addingTimeInterval(18), input: 60, load: 30, battery: 28),
        Sample(time: time.addingTimeInterval(20), input: 20, load: 30, battery: -11)
    ][...]
    let charge = TrendStyle.charging.runs(in: data, key: \.charging)
    #expect(charge.map(\.count) == [1, 1, 1])
    #expect(charge.first?.first?.time == time.addingTimeInterval(2))
    let discharge = TrendStyle.area.runs(in: data, key: \.discharging)
    #expect(discharge.map(\.count) == [1, 1])
    #expect(discharge.last?.last?.edge == -11)
    #expect(discharge.last?.last?.base == 0)
    #expect(TrendStyle.dashed.runs(in: data, key: \.input).map(\.count) == [3, 2])
}

@Test func englishBatteryStatusAndUnits() throws {
    let charge = try fixture(sensors: Sensors(batteryAmps: 2.5))
    let drain = try fixture(connected: false)
    let assist = try fixture()
    let idle = try fixture(sensors: Sensors(batteryAmps: 0))
    #expect(charge.state == "Charging")
    #expect(drain.state == "On battery")
    #expect(assist.state == "Discharging")
    #expect(idle.state == "Charging paused")
    #expect(amount(charge.batteryWatts) == "27.5 W")
    #expect(amount(3.24, "A", digits: 2) == "3.24 A")
}
