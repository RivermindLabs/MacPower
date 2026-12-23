# Mac Power · MacBook power and temperature monitor for macOS

[Build from source](#build-from-source) · [How measurements work](docs/measurements.md) · [FAQ](#frequently-asked-questions) · [MIT license](LICENSE)

**Mac Power** is a macOS menu bar app for Apple Silicon MacBooks. See live charger wattage, system power consumption and CPU temperature every two seconds. Click the menu bar to check battery charging speed, fan RPM and memory pressure.

Mac Power uses SwiftUI and AppKit. It runs on macOS 14 or later, with sensor support tested on an M2 Pro MacBook Pro. The temperature sensor map targets the M2 family. Other chips may show missing readings.

<p align="center">
  <img src="docs/images/macbook-power-flow.png" width="32%" alt="Power tab showing 62.1 W of charger input, 21.5 W of system load and 38.5 W going to the battery">
  <img src="docs/images/cpu-temperature-and-fans.png" width="32%" alt="Thermals tab showing a 59°C CPU average, both fan speeds and CPU and GPU temperature history">
  <img src="docs/images/mac-memory-pressure.png" width="32%" alt="Memory tab showing 16.3 GB in use, normal memory pressure and a breakdown of app, wired and compressed memory">
</p>

*Mac Power 1.9.2 with illustrative readings. Select a screenshot to see it at full size.*

## How many watts are charging my MacBook battery?

Open **Power** and look at **To battery**. In the example above, a 65 W adapter supplies 62.1 W to the Mac. The system uses 21.5 W while the battery takes in 38.5 W. The sensors update independently, so the readings can differ slightly in total.

| Label | What it means | Example |
| --- | --- | ---: |
| Adapter limit | Maximum power negotiated with the adapter | 65 W |
| Input | DC power entering the MacBook | 62.1 W |
| System | Power used by the Mac | 21.5 W |
| To battery | Power charging the battery | 38.5 W |
| From battery | Power supplied by the battery during discharge | — |
| USB devices | Power the Mac supplies to a charging phone or other USB-C device. Part of System, shown under it as **incl. USB** | — |

The wider arrow carries more power. The live **System** reading and its arrow follow the [menu bar wattage colors](#how-to-read-the-menu-bar). The **stacked power chart** keeps a fixed color for each series so you can follow it over time.

- **Red (Mac)** shows power used by the system. Red here means consumption, even at low loads.
- **Green (+ Charge)** sits above the red area. The thickness of the band shows how much power goes into the battery.
- **Orange (− Drain)** extends below zero when the battery supplies power.
- **The dashed line (Input)** tracks the charger reading independently.
- **The blue line (USB)** shows power supplied to a charging phone or other USB-C device. It sits inside the red area because the system reading already includes it.

When charger input holds steady, watch how the green band narrows as the red area grows. More power is going to the Mac and less to the battery. Hover to compare the readings in watts at the same instant, with the time shown below. Unrecorded time stays blank.

## How to read the menu bar

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-bar-dark.png">
  <img src="docs/images/menu-bar-light.png" width="307" alt="Mac Power menu bar example with 62.1 W charger input, 21.5 W system load and 59°C CPU temperature">
</picture>

- **Bolt** shows total charger input in watts. Green means the battery is charging. Orange means the battery is helping power the Mac. The reading stays neutral when charging pauses or data is unavailable.
- **Laptop** shows live system power. Blue means under 20 W, amber means 20 to 39.9 W and red means 40 W or more. These are visual guides. Only the thermometer reflects the macOS thermal state.
- **Thermometer** shows the average or hottest CPU sensor in °C. Its color follows the macOS thermal state, from green through amber and orange to red.

Hover over the menu bar item to read the battery and thermal states in words.

## Build from source

Use an Apple Silicon MacBook with macOS 14 or later, Swift 6 and the macOS SDK. The repository includes the arm64 [macmon helper and its license](Vendor/macmon/README.md). The build works offline after cloning.

```sh
git clone https://github.com/nguyentran4896/MacPower.git
cd MacPower
swift test
./build.sh
open "./Mac Power.app"
```

The build creates a locally signed app in the project folder. Look for the menu bar item. Choose **Quit** before opening a rebuilt version. For a single Terminal reading, run `"./Mac Power.app/Contents/MacOS/MacPower" --snapshot`.

## What can I monitor?

- **Power** shows input current and voltage, battery flow and estimated CPU, GPU, Neural Engine, RAM and built-in display backlight power.
- **Thermals** shows the CPU average, hottest sensor, performance and efficiency core averages, GPU, battery, NAND and fan RPM where available. The status label comes from [macOS thermal state](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property).
- **Memory** shows estimated app memory, wired and compressed memory, swap and [memory pressure](https://support.apple.com/guide/activity-monitor/view-memory-usage-actmntr1004/mac).

Blue identifies the CPU, purple the GPU and teal the RAM in the component bars and history charts. The temperature chart also uses a solid CPU line and a dashed GPU line. Thermal status and memory pressure have separate labels, with green for normal, orange for hot or high and red for critical. A warm thermal state appears in amber.

Choose 1, 5, 15 or 60 minutes and hover over the chart to inspect a sample. Open the gear menu to switch between **CPU Average** and **Hottest CPU Sensor**, hide the temperature or enable **Compact View When Plugged In**.

## Frequently asked questions

### Why is my MacBook discharging while plugged in?

The battery can supply part of the load while the adapter is connected. When Mac Power detects current flowing out of the battery, the orange **From battery** arrow joins the charger input. Check the live input and system load over several samples. The [power flow rules](Sources/MacPower/PowerDiagram.swift) and [charging tests](Tests/MacPowerTests/PowerTests.swift) show how the app handles this case.

### Can Mac Power measure power at the wall?

Mac Power measures DC input at the Mac. To include AC adapter losses, use an external wall power meter.

### Why does my CPU temperature differ from another app?

Mac Power averages valid CPU sensors by default. A utility that selects the hottest core, averages other components or samples at different times can show another value. [See the sensor selection and fallback rules](docs/measurements.md#temperature).

### Does it run a background service or save my history?

Mac Power keeps up to one hour of samples in memory. Quitting clears the samples and preserves display preferences. The component helper runs only while the Power tab is visible or during a Terminal snapshot. The app installs no login item and requires no administrator privileges. See the [sampling loop](Sources/MacPower/main.swift) and [component reader](Sources/MacPower/Components.swift).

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
