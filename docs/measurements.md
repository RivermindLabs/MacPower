# How Mac Power measures MacBook power, temperature and memory

[Mac Power overview](../README.md) · [Sensor tests](../Tests/MacPowerTests/PowerTests.swift) · [History and temperature tests](../Tests/MacPowerTests/MonitorTests.swift)

Mac Power samples the Mac every two seconds. It reads AppleSMC and AppleSmartBattery for power, uses a chip-specific map for temperatures and queries macOS memory statistics. Sensor keys are undocumented and can differ across Mac models. Testing covered a MacBook Pro with Apple M2 Pro and 32 GB RAM.

## Power

| Reading | Source | Interpretation |
| --- | --- | --- |
| Adapter limit | AppleSmartBattery adapter details | Negotiated maximum in watts |
| Input | PDTR, ID0R and VD0R | Input watts, amps and volts while connected |
| System | PSTR | Power used by the Mac |
| Battery | B0AC and B0AV | Signed battery current multiplied by battery voltage |
| USB devices | D1JI to D4JI and D1JV to D4JV | Output amps multiplied by volts, summed over the USB-C ports. System already includes it |
| Components | [macmon v0.12.2](../Vendor/macmon/README.md) | Estimates for chip, CPU, GPU, Neural Engine, RAM and built-in display backlight |

[SensorReader](../Sources/MacPower/Sensors.swift) validates key size, format and range. [Battery](../Sources/MacPower/Battery.swift) checks the external connection flag and falls back to registry data when needed, including the power-out details for USB devices, which can lag a minute behind. If DC watts are unavailable, it can use voltage multiplied by current. When disconnected, the app ignores stale input readings.

Each sample determines its own battery trace. The chart shows charging above 0.05 W in green and discharging below −0.05 W in orange. Idle or missing samples break both traces. Positive current after a disconnect is discarded until the readings agree. The chart reserves the full selected time window even when recording has just started.

The [power chart](../Sources/MacPower/Trends.swift) stacks charging power above the red system load area. For example, a 20 W load and 40 W of charging place the top edge at 60 W. The hover label still reads 40 W for charging. A 62 W charger input appears independently as a dashed line at 62 W. Power supplied to USB devices is recorded with every sample and drawn as a blue line from zero inside the system load area, which already includes it. If load is unavailable, the [stack](../Sources/MacPower/TrendSeries.swift) leaves a gap. Discharge extends downward from zero, including when a connected adapter needs help powering the Mac.

The [flow diagram](../Sources/MacPower/PowerDiagram.swift) compares the two output branches during charging and the two input branches when the adapter and battery both power the Mac. Each arrow has a minimum visible width. While a USB device draws power, the System node names that share of its reading. The chip estimate includes RAM. The backlight estimate covers only the built-in display backlight. Samples can arrive at different times.

## Temperature

The [M2 sensor map](../Sources/MacPower/Sensors.swift) uses eight candidate performance-core keys and four efficiency-core keys, plus GPU, battery and NAND sensors. The [aggregator](../Sources/MacPower/Monitor.swift) accepts temperatures from 10 to 125 °C. This filter excludes recurring low readings around 4.63 and 6.70 °C seen on inactive clusters during testing.

- **CPU average** gives equal weight to every valid CPU sensor in a sample.
- **Hottest sensor** selects the highest valid reading in that sample.
- **Peak** on the temperature chart is the highest CPU average in the selected time window.
- **Normal** and other thermal labels reflect the macOS thermal state.

If all CPU sensors are unavailable, the numeric display can reuse a reading for up to six seconds. The tooltip and Thermals tab flag it. The chart leaves the missing sample blank. A dash means a reading is unavailable. Before extending support to other chip families, compare the [Stats sensor map](https://github.com/exelban/stats/blob/dade4d547ed59433cd486e638e407b572a0ab797/Modules/Sensors/values.swift#L451-L466) and [MacMonitor sensor notes](https://github.com/ryyansafar/MacMonitor/blob/main/SENSORS.md) with readings from the target Mac.

## Memory and history

[Memory](../Sources/MacPower/Monitor.swift) estimates app memory from internal pages minus purgeable pages, then adds wired and compressed memory to calculate usage. Available memory is the remainder of physical RAM, including reclaimable cache. Values use binary GB. Swap is separate. Memory pressure comes from the kernel and can stay normal even with high RAM usage.

[History](../Sources/MacPower/Trends.swift) is kept in memory for up to one hour. Lines break across gaps longer than five seconds. The [app lifecycle](../Sources/MacPower/main.swift) releases the panel on close and stops component sampling when leaving the Power tab.

## Resource usage

On December 17, 2026 we measured Mac Power 1.6 on an M2 Pro with 32 GB RAM. During a 45-second run of the locally built app before the first panel open, CPU time averaged **0.84% of one core**. Three memory samples reported **14 MB** each. The component helper was absent.

A separate optimized test build started with 1,800 simulated history samples and a 15-minute chart window. Live sensor updates continued throughout. Each state had three seconds to settle followed by one 15-second observation. Memory is a single snapshot per row. Power includes the helper.

| State | CPU, one core | Memory |
| --- | ---: | ---: |
| Menu only, before opening | 0.47% | 15 MB |
| Power | 1.46% | 53 MB |
| Temperature | 1.13% | 40 MB |
| Memory | 1.27% | 46 MB |
| Menu after closing | 0.67% | 39 MB |

These short observations illustrate one machine and workload. Opening a panel can increase the memory footprint after closing it. The measurements do not predict long-term usage or battery life.

### Check your own Mac

1. Build and open the app using the [setup steps](../README.md#build-from-source).
2. Run `pgrep -x MacPower` to find the process ID. With one copy running, use `pid=$(pgrep -x MacPower)`.
3. Run `ps -p "$pid" -o time=` before and after a timed interval. Divide the increase in CPU seconds by elapsed seconds and multiply by 100.
4. Read the memory footprint with `top -l 1 -pid "$pid" -stats pid,command,mem`.
5. Check `pgrep -P "$pid" -x macmon` when switching tabs. Include the helper's CPU and memory while measuring the Power tab. Repeat after closing the panel.
