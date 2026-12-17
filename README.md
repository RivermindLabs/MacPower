# Mac Power · MacBook charging and temperature monitor for macOS

[Tiếng Việt](README.vi.md) · [Build from source](#build-from-source) · [How measurements work](docs/measurements.md) · [MIT](LICENSE)

**Mac Power** shows how many watts your MacBook draws from its charger, how much the Mac uses and how much goes into the battery. The macOS menu bar updates every two seconds. Click it to check CPU temperature, fan speed and memory pressure.

Built with SwiftUI and AppKit for Apple Silicon. The interface is in Vietnamese. In December 2026 we tested version 1.6 on a MacBook Pro with an M2 Pro. The temperature sensor map targets the M2 family. Other chips may show missing readings.

<p align="center">
  <img src="docs/images/power.png" width="32%" alt="MacBook charging diagram with 62.1 W input, 21.5 W system load and 38.5 W battery charging power">
  <img src="docs/images/thermal.png" width="32%" alt="CPU average and hottest sensor, P-core and E-core temperatures, GPU, fans and temperature history">
  <img src="docs/images/ram.png" width="32%" alt="Mac memory usage split into apps, wired and compressed memory with swap and pressure history">
</p>

*Mac Power 1.7 with illustrative readings. Left to right — Điện (power), Nhiệt (temperature) and RAM (memory).*

## How much power is actually charging the battery?

Open **Điện** and read **Nạp pin**. In the example above, a 65 W adapter supplies 62.1 W to the Mac. The computer uses 21.5 W while the battery takes in 38.5 W. The app reads each value independently, so the numbers can differ slightly in total.

| Label | What it means | Example |
| --- | --- | ---: |
| Bộ sạc | Negotiated adapter power limit | 65 W |
| Nguồn vào | Live DC input at the Mac | 62.1 W |
| Máy dùng | Power used by the system | 21.5 W |
| Nạp pin / Xả pin | Battery charging or discharging power | 38.5 W charging |

The wider arrow carries more power. In the **stacked power chart**, the dashed line shows charger input. The blue area shows system load and the thickness of the teal band above it shows battery charging power. With a steady input, a wider blue area and a narrower teal band mean more power is going to the Mac and less to the battery.

Orange below zero shows battery discharge. Hover to read the individual values at the same instant. The chart leaves unrecorded time blank.

## How to read the menu bar

- **Bolt** shows live input in watts when connected to power.
- **Laptop** shows system load in watts.
- **Thermometer** shows the average or hottest CPU sensor in °C.

## Build from source

Use an Apple Silicon MacBook with macOS 14 or later, Swift 6 and the macOS SDK. The repository includes the arm64 [macmon helper and its license](Vendor/macmon/README.md). The build works offline after cloning.

```sh
git clone https://github.com/nguyentran4896/MacPower.git
cd MacPower
swift test
./build.sh
open "./Mac Power.app"
```

The build creates a locally signed app in the project folder. Look for the menu bar item. Quit the running copy with **Thoát** before opening a rebuilt version. For a single Terminal reading, run `"./Mac Power.app/Contents/MacOS/MacPower" --snapshot`.

## What can I monitor?

- **Điện** shows input current and voltage, battery flow and estimated CPU, GPU, Neural Engine, RAM and built-in display backlight power.
- **Nhiệt** shows the CPU average, hottest sensor, performance and efficiency core averages, GPU, battery, NAND and fan RPM where available. The status label comes from [macOS thermal state](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property).
- **RAM** shows estimated app memory, wired and compressed memory, swap and [memory pressure](https://support.apple.com/guide/activity-monitor/view-memory-usage-actmntr1004/mac).

Choose 1, 5, 15 or 60 minutes and hover over the chart to inspect a sample. Use the gear menu to switch the thermometer between average and hottest CPU sensor, hide it or compact the power display.

## Frequently asked questions

### Why is my MacBook discharging while plugged in?

The battery can supply part of the load while the adapter is connected. When Mac Power detects current flowing out of the battery, the orange **Xả pin** arrow joins the charger input. Check the live input and system load over several samples. The [power flow rules](Sources/MacPower/PowerDiagram.swift) and [charging tests](Tests/MacPowerTests/PowerTests.swift) show how the app handles this case.

### Can Mac Power measure power at the wall?

Mac Power measures DC input at the Mac. To include AC adapter losses, use an external wall power meter.

### Why does my CPU temperature differ from another app?

Mac Power averages valid CPU sensors by default. A utility that selects the hottest core, averages other components or samples at different times can show another value. [See the sensor selection and fallback rules](docs/measurements.md#temperature).

### Does it run a background service or save my history?

Mac Power keeps up to one hour of samples in memory. Quitting clears the samples and preserves display preferences. The component helper runs only while the power tab is visible or during a Terminal snapshot. The app installs no login item and requires no administrator privileges. See the [sampling loop](Sources/MacPower/main.swift) and [component reader](Sources/MacPower/Components.swift).

### How much CPU and memory does it use?

We measured Mac Power 1.6 for 45 seconds on an M2 Pro with 32 GB RAM. The app averaged **0.84% of one CPU core** and used **14 MB** of memory before the first panel open. [See panel measurements, test conditions and limitations](docs/measurements.md#resource-usage).

## How to verify a reading

1. Check [battery input and voltage](Sources/MacPower/Battery.swift) against the adapter and battery samples in the Terminal snapshot.
2. For temperature, compare the same [set of CPU sensors](Sources/MacPower/Sensors.swift) and the same time window. The [temperature tests](Tests/MacPowerTests/MonitorTests.swift) cover sleeping cores and missing data.
3. When comparing memory with Activity Monitor, check pressure separately from the number of gigabytes in use.

## Contact and corrections

Maintained by [Nguyen Tran](https://github.com/nguyentran4896). [Report a sensor issue](https://github.com/nguyentran4896/MacPower/issues/new) with your chip, macOS version and the affected reading. Omit serial numbers and personal paths.

## License

Mac Power is available under the [MIT License](LICENSE). The bundled [macmon v0.12.2](https://github.com/vladkens/macmon/releases/tag/v0.12.2) retains its [own MIT notice](Vendor/macmon/LICENSE).
