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
    private var lastReading: MenuReading?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = status.button else { return }
        button.target = self
        button.action = #selector(toggleDetails)
        button.imagePosition = .imageOnly
        popover.behavior = .transient
        popover.delegate = self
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
                              battery: battery?.batteryWatts, cores: heat.cores, gpu: heat.gpu,
                              used: memory.used, pressure: memory.pressure))
        if heat.cpu == nil, let recent = history.recentCPU(at: now) {
            heat.cores = recent
            heat.cpuFromHistory = true
        }
        let settings = UserDefaults.standard
        let showTemperature = !settings.bool(forKey: "hideTemperature")
        let reading = MenuReading(battery, cores: showTemperature ? heat.cores : CPUReadings(),
                                  useMaximum: settings.bool(forKey: "maximumCPU"),
                                  compact: settings.bool(forKey: "compactMenu"),
                                  showPlaceholder: showTemperature && Temperatures.chip.hasPrefix("Apple M2"))
        let tooltip = reading.description + (heat.cpuFromHistory && showTemperature ? " (mẫu gần nhất ≤ 6 giây)" : "")
        if let button = status.button,
           button.toolTip != tooltip || lastReading?.compact != reading.compact {
            lastReading = reading
            button.image = reading.image()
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
    if let battery = Battery.read(SensorReader()) {
        print(MenuReading(battery).description, battery.state, amount(battery.batteryWatts),
              amount(battery.inputAmps, "A", digits: 2), amount(battery.inputVolts, "V", digits: 2))
    }
    print(Temperatures.chip, SensorReader().temperatures(), Memory.read())
    if let parts = Components.snapshot() { print(parts) }
} else {
    let app = NSApplication.shared
    let delegate = PowerApp()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
