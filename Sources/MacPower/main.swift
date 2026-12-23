import AppKit
import SwiftUI

@MainActor
final class PowerApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let reader = SensorReader()
    private var battery: Battery?
    private var components: Components?
    private var monitor: Task<Void, Never>?
    private var loading = true
    private var panel = Panel.power
    private var history = History()
    private var heat = Temperatures()
    private var memory = Memory(total: 0)
    private var menuAppearance: NSKeyValueObservation?
    private var lastScheme: ColorScheme?
    private var lastCompact: Bool?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = status.button else { return }
        button.target = self
        button.action = #selector(toggleDetails)
        button.imagePosition = .imageOnly
        popover.behavior = .transient
        popover.delegate = self
        // The menu bar appearance can change independently of the app, including at launch.
        menuAppearance = button.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.updateMenu() }
        }
        refresh()
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func refresh() {
        sample(details: popover.isShown)
        if popover.isShown { updatePanel() }
    }

    private func sample(details: Bool) {
        battery = Battery.read(reader, details: details)
        heat = reader.temperatures(details: details)
        memory = Memory.read()
        let now = Date()
        history.append(Sample(time: now, input: battery?.inputWatts, load: battery?.systemWatts,
                              battery: battery?.batteryWatts, devices: battery?.deviceWatts, cores: heat.cores, gpu: heat.gpu,
                              used: memory.used, pressure: memory.pressure))
        if heat.cpu == nil, let recent = history.recentCPU(at: now) {
            heat.cores = recent
            heat.cpuFromHistory = true
        }
        updateMenu()
    }

    private func updateMenu() {
        let settings = UserDefaults.standard
        let showTemperature = !settings.bool(forKey: "hideTemperature")
        let reading = MenuReading(battery, cores: showTemperature ? heat.cores : CPUReadings(),
                                  useMaximum: settings.bool(forKey: "maximumCPU"),
                                  compact: settings.bool(forKey: "compactMenu"),
                                  showPlaceholder: showTemperature && Temperatures.chip.hasPrefix("Apple M2"))
        guard let button = status.button else { return }
        // The menu bar can use a different appearance from the popover.
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let scheme: ColorScheme = dark ? .dark : .light
        var tooltip = reading.description
        if heat.cpuFromHistory && showTemperature { tooltip += " (reading up to 6 seconds old)" }
        if let battery, battery.external { tooltip += " · " + battery.state }
        if reading.showCPU { tooltip += " · Thermal status " + heat.status }
        if button.toolTip != tooltip || lastCompact != reading.compact || lastScheme != scheme {
            lastCompact = reading.compact
            lastScheme = scheme
            button.image = reading.image(scheme: scheme, thermal: heat.state)
            button.toolTip = tooltip
            button.setAccessibilityLabel("Mac Power. " + tooltip)
        }
    }

    private func updatePanel() {
        let view = Details(battery: battery, components: components, loading: loading,
                           heat: heat, memory: memory, history: history, panel: panel,
                           select: { [weak self] in self?.selectPanel($0) })
        let controller: NSHostingController<Details>
        if let current = popover.contentViewController as? NSHostingController<Details> {
            controller = current
            controller.rootView = view
        } else {
            controller = NSHostingController(rootView: view)
            popover.contentViewController = controller
        }
        let size = controller.sizeThatFits(in: NSSize(width: Details.width, height: 800))
        if popover.contentSize != size { popover.contentSize = size }
    }

    @objc private func toggleDetails() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = status.button else { return }
        components = nil
        loading = true
        sample(details: true)
        updatePanel()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func popoverDidShow(_ notification: Notification) {
        syncMonitor()
    }

    private func selectPanel(_ next: Panel) {
        panel = next
        syncMonitor()
        updatePanel()
    }

    private func syncMonitor() {
        guard panel == .power else {
            stopMonitor()
            return
        }
        guard monitor == nil else { return }
        loading = true
        monitor = Task {
            await Components.monitor { [weak self] result in
                guard let self, !Task.isCancelled, self.popover.isShown else { return }
                self.components = result
                // Show the first result immediately. Batch later values with the menu tick.
                if self.loading {
                    self.loading = false
                    self.updatePanel()
                }
            }
        }
    }

    private func stopMonitor() {
        monitor?.cancel()
        monitor = nil
        components = nil
    }

    func popoverWillClose(_ notification: Notification) {
        stopMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        if !popover.isShown { popover.contentViewController = nil }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.cancel()
    }
}

if CommandLine.arguments.contains("--snapshot") {
    let reader = SensorReader()
    if let battery = Battery.read(reader) {
        print(MenuReading(battery).description, "·", battery.state, amount(battery.batteryWatts))
        if battery.external {
            print("Adapter limit", amount(battery.adapterLimit), "· Input",
                  amount(battery.inputAmps, "A", digits: 2), "at", amount(battery.inputVolts, "V", digits: 2))
        }
        if let watts = battery.deviceWatts { print("USB devices", amount(watts, digits: 2)) }
    } else {
        print("Battery unavailable")
    }
    let heat = reader.temperatures()
    print(Temperatures.chip, "· Thermal status", heat.status)
    print("CPU average", degrees(heat.cpu), "· Hottest CPU sensor", degrees(heat.cores.maximum),
          "· P-cores", degrees(heat.cores.performance), "· E-cores", degrees(heat.cores.efficiency))
    print("GPU", degrees(heat.gpu), "· Battery", degrees(heat.battery), "· SSD", degrees(heat.storage))
    print("Fan 1", amount(heat.fan0, "RPM", digits: 0), "· Fan 2", amount(heat.fan1, "RPM", digits: 0))

    let memory = Memory.read()
    print("Memory in use", amount(memory.used, "GB"), "of", amount(memory.total, "GB"),
          "· Pressure", memory.pressure?.title ?? "Unknown", "· Swap", amount(memory.swap, "GB"))
    print("Apps", amount(memory.apps, "GB"), "· Wired", amount(memory.wired, "GB"),
          "· Compressed", amount(memory.compressed, "GB"))
    if let parts = Components.snapshot() {
        print("Chip and RAM", amount(parts.chipPower, digits: 2), "· Display backlight", amount(parts.displayPower, digits: 2))
        print("CPU", amount(parts.cpuPower, digits: 2), "· GPU", amount(parts.gpuPower, digits: 2),
              "· RAM", amount(parts.ramPower, digits: 2), "· Neural Engine", amount(parts.anePower, digits: 2))
    } else {
        print("Component data unavailable")
    }
} else {
    let app = NSApplication.shared
    let delegate = PowerApp()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
