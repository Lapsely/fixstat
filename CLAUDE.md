# FixStat — notes for AI coding assistants

FixStat is a free, open-source macOS menu bar monitor (an iStat Menus / Stats
alternative) for board-level Mac repair technicians. Its key differentiator is
**model-specific, verified sensor names** instead of raw SMC/HID keys, plus
technician-grade battery data. See `README.md` for the user-facing description and
`CONTRIBUTING.md` for contributor workflows.

Personal, machine-specific notes may exist in a git-ignored `CLAUDE.local.md`.

## Hard rules

- **Never write to the SMC.** Read-only access only. Fan control, charge limits and
  anything else that needs SMC writes is out of scope. The C shim implements only the
  key-info, read-bytes and read-index commands and rejects everything else.
- **No sudo / root.** No `powermetrics` or other root-only tools. The one approved
  exception is the optional full SSD surface scan (read-only, see Diagnostics tools).
- **MacSensors and CMacSensors must build for macOS 10.13** (Intel) / 11 (Apple Silicon):
  they are compiled for older macOS outside SwiftPM (which raises the deployment target
  to 12) for tools and the app. Guard newer APIs with `#available` or
  use older equivalents: `ioMainPort` instead of `kIOMainPortDefault`, the pre-10.15
  `FileHandle` methods, no `formatted()` / `.withoutEscapingSlashes` without a check.
- Private APIs are allowed (no App Store, no sandbox): `IOHIDEventSystemClient` for Apple
  Silicon temperatures, the `AppleSMC` user client (read-only) for SMC keys.
- No new dependencies (brew, SPM packages, code generators) without discussing it first.
- Reference code: `exelban/stats` (MIT). If code is ever copied or adapted, keep its
  license notice and cite the source file in a comment and in the README.
- Code, code comments and commit messages are in English.

## Privacy (very important)

- Never commit battery serials, device serials, UUIDs, or paths containing a user name.
  Example outputs and test data must be masked.
- Serial numbers are masked in every output (first 3 characters kept, the rest `*`);
  shown only with `sensordump --include-serial`, and in exported reports only when the
  technician turns on `Pref.reportFullSerial` ("Show full serial numbers in reports", off by
  default; the in-app device card and battery details stay masked).
- Pre-commit hook: `.githooks/pre-commit` → `scripts/privacy-scan.sh --staged`
  (enable with `git config core.hooksPath .githooks`). It reads the current Mac's
  serials / UUID from ioreg at runtime, so the literal values are never stored, and
  checks generic patterns: UUIDs, unmasked `Serial*`/`UUID` keys, Apple-style serial
  tokens (10–12 / 17–18 chars), `/Users/<name>/` paths. Escape hatch: `privacy:allow`
  on the line. Binary files (screenshots) are not scanned — check them by eye.
- `scripts/privacy-scan.sh --history` scans every commit.

## Sensor naming

Apple Silicon CPU/GPU die sensors measure **thermal zones within a cluster**, not
individual cores. Never name them per core ("P-core 1"). Use ids like
`cpu.pcluster.1`, `cpu.ecluster.2`, `gpu.cluster.1` with display names like
"Performance cluster 1" / "Performans kümesi 1".

## Sensor map (`SensorMaps/sensor-map.json`)

- `models` (keyed by `hw.model`) + `chips` (keyed by `machdep.cpu.brand_string`) +
  `patterns` (regex on the raw key and/or HID name; `$1` captures in the id).
- Lookup is layered, first match wins: **model** entry (`verified` or `estimated`) →
  **chip** entry (always estimated) → **pattern** (always estimated). A model entry
  always wins. Unmatched sensors are listed separately with their raw names.
- Chip entries also carry `ignored` / `derived` (hidden and not polled unless the model
  entry names the key). They name the SMC-only CPU / GPU die zones of Apple Silicon after
  M1 (see Hardware findings); M1 Max / M2 Max reuse the CPU entries of the Pro chip
  (assumed, not recorded). M3 GPU pairs wander more (≈ 0.6 °C), so the analyzer allows a looser
  offset for `Tg` than for `Tp` / `Te`; its `Tp1*` / `Te0O–P` are cluster aggregates (derived).
- Model entries exist for the bench-recorded Macs (Mac14,2 / 14,7 / 14,9 / 15,3 / 15,12 / 16,12,
  MacBookAir6,1 / 10,1, MacBookPro15,2 / 18,3; `sensormap propose` on the lab records, keys that
  stayed constant through every test except SoC dies moved to `ignored`; only the M1 Air map was
  reviewed by hand). Records of faulty units (MacBookAir7,2, MacBookAir9,1) are not used.
- Model entries also carry `ignored` (never plausible / constant calibration keys) and
  `derived` (SMC aggregates of other sensors, e.g. Apple Silicon `Tp2a/b/x/z`, `Tc*`);
  both appear only in raw lists and are never polled by the app.
- The id is the localization key; display names are not stored in the JSON.
- Ids are renumbered 1…n per base (`cpu.pcluster.1…7`), except PMU channels, which keep
  hardware numbers (`pmu.ntc.3` = "PMU tdev3").
- A user's own map (`~/Library/Application Support/FixStat/sensor-map.json`) is layered on
  top; `Entry.name` holds user-defined display names.

## Sensor mapping tool (`sensormap`)

- `sensormap record`: idle baseline, single/all-core CPU, Metal GPU, SSD write/read and a
  charger unplug/replug test; samples every HID and SMC temperature at 1 Hz, and CPU / GPU power
  (`Sample.cpuPower` / `gpuPower`: IOReport on Apple Silicon, SMC `PCPT` / `PCPC` / `PCPG` on Intel; the
  lab turns them into the cooling's °C per W, references first); recordings go
  to git-ignored `local/sensormap/`. `--quick` (all cores, GPU, SSD, 30 s each, ≈ 3 min)
  gave the same ids for all 64 sensors of the M1 Air and verified 14 of 16 (the other two
  are charger sensors).
- The recording, report and proposal code lives in the library (`SensorRecording`,
  `SensorLoadTests`, `SensorMapReport`, `SensorMapProposer`) so other tools can use it.
- `sensormap report FILE...`: per-sensor rise for each test.
- `sensormap propose FILE... [--write SensorMaps/sensor-map.json]`: names from pattern rules;
  `verified` only when the test matching the group gave ≥ 1.5 °C and ≥ 90 % of the sensor's
  strongest rise (cpu → single/all, gpu → gpu, ssd → ssd, battery → charging,
  board.charger/psu → charging); everything else `estimated`. SMC keys that read the same
  physical sensor as a HID service are noted as aliases. Hand review is expected.

## Hardware findings (reference machine: MacBookAir10,1 / M1, macOS 26)

- SMC works on Apple Silicon via the `AppleSMC` user client (≈1500 keys, ≈150 `T*`).
  Types: `flt ` (little-endian float), `ioft` (8-byte LE 48.16 fixed point), `ui*`/`si*`
  big endian, `fpXY`/`spXY` fixed point. `#KEY` is `ui32`.
- **HID `LocationID` = SMC key FourCC** (e.g. "gas gauge battery" → `TG0B`,
  "pACC MTR Temp Sensor2" → `Tp2i`, "PMU tdie1" → `TP1l`, "NAND CH0 temp" → `TN0n`).
- PMU `tdev` channels are board NTCs; SMC keys give them meaning. Aliases found on M1:
  TCHP=TP7d (charger), TW0P=TP4d (Wi-Fi), TIOP=TP3d (I/O), TPMP=TP5d (PMU), TMVR=TP8d
  (memory VR), TPSP=TR5d (power input), TSCD=TR4d, TH0T/TH0x=TR2d (SSD), TB2T=TG2B.
- Unpopulated NTC channels read ≈ −22 °C and are listed as `ignored`.
- **Apple Silicon after M1** (M1 Pro, M2, M2 Pro, M3, M4 recorded): no pACC / eACC / GPU MTR HID
  services; the CPU / GPU die zones exist only as SMC keys `Tp..` (P clusters), `Te..`
  (E cluster, active at idle), `Tg..` (GPU). CPU keys come in triplets: raw, calibrated
  (= raw + a constant offset, the value shown) and a noisier peak; GPU keys in pairs (raw,
  calibrated). A power-gated cluster reads 0 (raw) / the offset (≈ 5–10 °C), so cpu / gpu
  values below `SMC.minimumActiveDieTemperature` (15 °C) count as no reading. M4 also has
  cluster averages / peaks (`Tp3*`, `Te0U–X`); M2 Pro has constant `Tf..` calibration keys.
  Which key is which was derived from the recordings (constant offset between neighbours),
  not from key names (the triplets are not aligned to the key alphabet on M4).
- While the panel is closed, the menu bar CPU temperature reads HID plus the SMC keys of the
  cpu / gpu groups (Intel and Apple Silicon after M1 have no HID die sensors).
- Power rails (`PowerRails`, `sensordump --rails`): SMC keys `V…` / `I…` / `P…` sharing their
  last three characters are one rail (V / A / W); on Apple Silicon the PMU's bucks (`P0b`…) and
  LDOs (`P0l`…), `R` = second PMU, plus `PSTR` (system), `PDTR` (DC in), `PPBR` (battery rail).
  M1: `P0b` = P-cluster CPU, `P1b` = GPU (from load tests); names differ per chip, so they come
  from bench recordings, which keep the mean of every rail per phase. SoC component power from
  IOReport (`EnergySampler`, private libIOReport via dlopen, no root): the PMP group's "Energy
  Counters" (M1: E / P clusters, GPU, DRAM, DCS, display (DISP), SOC_AON, SOC_REST, ISP, AVE, MSR)
  win; the "Energy Model" group fills in the rest (PCIe). macOS 27 froze the PMGR CPU channels of
  "Energy Model" (they keep their boot value), so on 27 only PMP gives CPU power. Tools > Power analysis (`PowerAnalyzer` in the core, 1 s, only
  while open; `PowerView` / `LegacyPower`; snapshot `--power` / `--tool power`). CPU section:
  cluster active share and mean frequency while active from IOReport "CPU Stats" (complex
  performance states) with MHz from the `pmgr` tables `voltage-states1-sram` (E) /
  `voltage-states5-sram` (P) (Hz on M1, kHz assumed when smaller); the thermal state, and on
  Intel the CPU speed limit from `pmset -g therm` (`ThermalStatus`; below 100 % = throttled).
- Live monitor (Tools › Live monitor; `LiveMonitor` in the core, `LiveMonitorView` / `LegacyLiveMonitor`,
  snapshots `--live-window --wait N` / `--tool live --wait N`): up to six channels (PSTR / PDTR /
  PPBR, every rail's V / A / W, named temperature sensors, fan actual / target, battery voltage,
  current, temperature, cells), 4 / 2 / 1 samples a second on a background queue with its own SMC
  connection, only the chosen channels read; last 10 min on screen, numbered markers, recording
  (up to 2 h) and CSV export (ISO time, seconds, a column per channel, marker). The AppKit window
  draws its charts by hand (Swift Charts needs macOS 13).
- HID power page (0xff08) voltage/current events return implausible raw values; they are
  behind `sensordump --hid-power` and marked experimental.
- Battery (`AppleSmartBattery`): macOS 27 moved the gauge data into child nodes:
  `AppleSmartBatteryPack` (`BatteryData`: design / raw capacities, temperature, chemistry,
  lifetime) and one `AppleSmartBatteryBank` per series cell (`BatteryData`: CellVoltage, Qmax,
  WeightedRa, DOD0); `BatteryReader.properties()` fills the classic layout from them (macOS
  11–26 publish everything on the battery node). Health = `AppleRawMaxCapacity / DesignCapacity`;
  `CurrentCapacity/MaxCapacity` is % on Apple Silicon and mAh on Intel (the ratio works
  for both). Cell voltages in `BatteryData.CellVoltage`. Mojave (MacBookAir6,2, 10.14.6) publishes four
  `CellVoltage` slots on the battery node (4129, 4128, 0, 0 on a 2-cell pack): trailing zeros are dropped
  when the other cells make up the pack voltage; its `BatteryData` has `QmaxCell0/1` (cell 0 implausible,
  not read), no `Qmax` list, lifetime record or chemistry, so before macOS 11 missing gauge data is info.
- Real adapter input power is `PowerTelemetryData.SystemPowerIn` (Apple Silicon only).
  Telemetry `BatteryPower` is negative both while charging and discharging, and
  `SystemLoad` = SystemPowerIn − BatteryPower, so neither is used directly; system power
  is derived as input − battery V×I − AdapterEfficiencyLoss.
- `CellAnalysis` flags a cell below 2.5 V as over-discharged whatever the spread, and says the
  cells cannot be compared when every Qmax equals the design capacity (gauge defaults: a new
  pack or a gauge that lost power, e.g. a pack left flat for months: cycle 1, 0 mA on the
  adapter). `-FixStatSampleCells 300,3600,3600` fakes cell voltages for checking the panels.
- Cell spread grows while charging near the top of charge (≈ 100 mV is possible on an aged
  pack), hence the default imbalance warning threshold of 50 mV.
- `LifetimeData` temperatures: maximum / minimum are tenths of a degree on some gauges (M1, Mac14,7,
  Intel) and whole degrees on others (Mac14,2, Mac15,x, Mac16,1, Mac17,3); the maximum decides
  (> 100 = tenths). The average is tenths everywhere; implausible ones (1 on Intel, a wrapped
  negative on MacBookPro17,1) are dropped. `CycleCountLastQmax` lives in `LifetimeData`.
- `TimeAtHighSoc` (`ChargeHistogram`): 32-bit LE hour counters. M2 and later gauges: 28 counters adding up to the
  operating time, read as 4 charge bands × 7 temperature bins, the last band the highest charge (most hours on every
  bench Mac; band limits unknown, not confirmed); M1 / Intel: 4 counters of time at a high charge. macOS 27 on M1
  keeps it in each bank's `LifetimeData`. ≥ 80 % of the life at a high charge = "kept on the adapter" advice.
  `DailyMinSoc` / `DailyMaxSoc` = today's range.
- Not charging (`ChargingText.notCharging`, adapter connected, not charging): macOS' power source API first
  (`BatteryFailureModes`, `BatteryHealthCondition`, `Is Charged`; `PowerSourceState`), then the permanent failure
  flag, full, an adapter at ≥ 90 % of its rating, a hold at 75 – 85 % (probably Optimized Charging / a charge
  limit), a battery ≥ 40 °C, else the raw `NotChargingReason`. Seen bits: Apple Silicon 0x80 = no adapter,
  0x400001 = full; Intel 1 = no adapter, 4 = full (bits differ between the two).
- `PackHistory`: lifetime `MinimumPackVoltage` / series cells below 2.5 V is shown as either a deep
  discharge or a reading taken while the pack was disconnected in a repair (the gauge keeps one pack
  voltage; never-opened bench Macs read ≥ 2.85 V, only repaired ones lower); Qmax measured ≥ 30
  cycles ago = the health value may be stale (bench: 0 – 7 cycles).

## App architecture (`Sources/FixStat`)

- One app for macOS 10.13+ (Intel) / 11+ (Apple Silicon). `main.swift` picks the interface:
  macOS 14+ → SwiftUI (`FixStatApp`, every declaration marked `@available(macOS 14.0, *)`);
  older → AppKit (`Sources/FixStatLegacy`; `--legacy-ui` forces it for
  testing). The AppKit module must work on 10.13: no SwiftUI / Combine / FormatStyle and
  **nothing that calls the Swift concurrency runtime** (missing before macOS 12). It is
  compiled in **Swift 5 mode without actor annotations**: in Swift 6, a `@MainActor`
  class called from AppKit gets main-actor checks that call `MainActor` metadata — weak
  linked, so it loads, but calling it crashed on Big Sur (MacBookAir6,1, macOS 11.7).
  Use target/selector timers. `scripts/simulate-old-macos.sh` runs the x86_64 slice with
  every weak-linked library taken away (Rosetta) and `package-release.sh` refuses to
  package if the AppKit interface does not survive; `scripts/check-weak-imports.sh`
  catches non-weak imports from weak libraries.
- SwiftUI `MenuBarExtra(.window)` + `Settings` scene + tool `Window`s, LSUIElement app.
- Dock icon (`DockIcon`, both interfaces): macOS pushes the windows of LSUIElement apps behind
  others, so while a titled FixStat window (tool window, Settings) is open the app switches to
  the regular activation policy (Dock icon, ⌘-Tab) and back to accessory when the last one
  closes; `Pref.showInDock` keeps it regular. The AppKit interface then has its own main menu
  (FixStat / Edit / Window).
- AppKit interface (`LegacyApp`): `NSStatusItem` + transient `NSPopover` (a global mouse
  monitor closes it on outside clicks) with `LegacyPanelController` — default and
  technician panels built from NSStackViews that are rebuilt only when their structure
  changes and otherwise updated in place from `MonitorCore.onUpdate`;
  `LegacySettingsController` (General / Thresholds / Sensors, controls bound to
  UserDefaults, so both interfaces share preferences). The technician panel is taller
  than the 768 px screen of an 11" MacBook Air: the popover would be squeezed and clip
  labels, so the sensor list is shortened to the screen's visible height (`maxHeight`). Battery icon: SF Symbol on 11+,
  drawn by hand before. Tool windows (`LegacyTools`) describe their content as `Block`s
  (sections, rows, tables, findings, tiles, actions) that `LegacyDocumentView` renders as
  a scrolling document; their texts come from core helpers (`DeviceText`,
  `BatteryDetailText`, `SleepText`, …) shared with the SwiftUI windows. Session results
  (hardware check, device card, crash scan, sleep analysis, test results) live in
  `MonitorCore`; the SwiftUI `Monitor` exposes them as observed computed properties.
  Test runners are core classes (`StressTestRunner`, `MemoryRunner`, `SSDRunner`,
  `FullSSDRunner`, `CapacityRunner`: main thread, `onChange` callbacks, GCD for the
  background work, pre-10.15 `FileHandle` methods); the SwiftUI runners are thin observed
  wrappers and UI-only steps (bringing a window to the front) are closures. Reports:
  `SensorReport` (CSV / JSON) and `ReportPDF` + `ReportData` (the A4 customer report, drawn
  with AppKit text into a PDF context) are in the core and used by both interfaces.
  Notifications (`LegacyNotifications`): UserNotifications from 10.14, NSUserNotification
  on 10.13, installed as `AlertManager.sender` before the core starts. "Open at login"
  (`LegacyLoginItem`): SMAppService on macOS 13, a per-user launch agent
  (`~/Library/LaunchAgents/io.github.burakfixlab.fixstat.login.plist`, `open -b`) before.
- `scripts/build-app.sh` compiles with clang/swiftc directly (SwiftPM raises the deployment
  target to 12): x86_64 for 10.13, arm64 for 11, lipo; the Swift runtime for < 10.14.4 is
  copied to Contents/Frameworks (rpath after /usr/lib/swift); frameworks newer than 10.13
  (SwiftUI, Charts, UserNotifications, …) end up weak-linked — check with `otool -L`.
  C functions of frameworks that have a Swift overlay can bind through the overlay: the
  x86_64 (10.13) slice bound `CMSampleBufferGetImageBuffer` /
  `CMVideoFormatDescriptionGetDimensions` to libswiftCoreMedia, which re-exports CoreMedia
  only on recent macOS (the back-deploy copy does not). `CameraCapture` therefore looks
  them up with dlsym (`CoreMediaFunctions`). Check
  `nm -m -arch x86_64 … | grep '(from libswift' | grep -v ' _$s'` for C symbols after adding
  such code (currently none).
  Building for macOS 11 changes a few SwiftUI defaults (e.g. wider menu buttons): the
  technician footer uses small controls. `swift build` / `swift test` (SwiftPM, macOS 14)
  are for development and tests only.
- `Sources/FixStatCore` holds everything both interfaces share, under the same rules as
  the AppKit module (Swift 5 mode, no actors, 10.13): `MonitorCore`, `Pref`,
  `AlertManager` (rules; delivery through `AlertManager.sender`), `OffStateRecorder`,
  `UnexpectedShutdown`, `DisplaySensor` / `SensorNames`, `Format` and the `*Text` helpers
  (`BatteryText`, `SSDText`, `SleepText`, …). Guard newer Foundation APIs too
  (`UnitInformationStorage` is 10.15+). The x86_64 slice of `build-app.sh` is the check.
- `MonitorCore` polls battery (IORegistry), HID + selected SMC keys and CPU/memory with a
  block timer on the main run loop and calls `onUpdate` after each refresh. The SwiftUI
  `Monitor` (@MainActor @Observable) is a thin wrapper: it copies the core's values,
  assigning only what changed (whole Equatable values) to limit view updates, and keeps
  the session's test results for reports. Panel open → full refresh at the chosen interval; closed → only battery + HID
  (menu bar CPU temperature), at most every 5 s, timer tolerance 20 %. Battery history is
  recorded every 60 s regardless.
- Menu bar CPU temperature = hottest `cpu` group sensor.
- Battery service warning in the battery card of both panels (`MonitorCore.batteryWarning`): macOS' own condition when it is not
  Good / Normal. IOPS publishes no condition on macOS 27 (checked on a pack with "Service Recommended"), so it is read with
  system_profiler in the background, at launch and at most once an hour when the panel opens.
  The raw value ("Check Battery", "Fair", "Poor") is shown untranslated in every language on purpose; macOS itself shows
  all three as "Service Recommended". `-FixStatSampleBatteryCondition "Check Battery"` pretends one.
- `HardwareProfile` (MacSensors): notebook / all-in-one (iMac) / desktop (Mac mini, Studio,
  Pro) from the product name, then the model identifier (recent Apple Silicon models are all
  `MacNN,N`), then lid / battery; plus `hasBattery` (`BatteryInstalled`). Without a battery
  the battery tools, settings, alerts and the adapter line are hidden; the hardware check
  lists only `HardwareCheck.items(for:)` (no keyboard / trackpad / lid off notebooks, no
  display / camera / microphone / light sensor on desktops). Test on this Mac with
  `-FixStatHardwareKind desktop|allInOne|notebook`.
- At launch the SMC is enumerated in the background (seconds on old Intel SMCs; a High
  Sierra iMac froze briefly at launch before); `--snapshot` / `--export` build synchronously.
- Update check (`UpdateChecker`, both interfaces): the only network access. Once a day (first 60 s
  after launch, `Pref.checkForUpdates`, on by default) it reads
  `api.github.com/repos/Lapsely/fixstat/releases/latest` (stable releases only), remembers
  the result (`update.*` defaults), notifies once per new version (`AlertManager.Kind
  .updateAvailable`, outside the alerts switch) and shows a "FixStat X is available · Download"
  line at the top of the panel; Settings has the switch, status and "Check now". Nothing is
  downloaded or installed. Never during `--snapshot` / `--export`; `-FixStatSampleUpdate 1.3.0`
  fakes a newer release. Keep the README privacy section in sync.
- Feedback (`FeedbackForm`, `FeedbackText`, core): "Send feedback…" in Settings › About and "Report this part…"
  under a battery / adapter whose originality check is not "consistent" open the project's Google Form prefilled
  (`entry.*` ids in `FeedbackForm.Entry`; Mac model, macOS, FixStat version, parts.json fields + check evidence).
  The browser shows the form and the user presses Submit: no network access from FixStat itself. Never put
  serials, lot codes (only the last ManufacturerData string, the cell maker) or identifiers in it. User reports
  are field observations, never merged into parts.json as genuine without the owner's review.
  `-FixStatSamplePartReport YES` offers the report for genuine parts too.
- Appearance setting (System / Light / Dark) sets `NSApp.appearance`;
  `AppearancePreference.apply()` must tolerate `NSApp == nil` (UserDefaults notifications
  can arrive before NSApplication exists).
- MenuBarExtra pitfalls (all handled):
  - a ScrollView in the panel has no ideal height and collapses → explicit heights;
  - `onDisappear` is not reliably called when the panel closes, and the window grows but
    never shrinks, resizing from the bottom → `PanelWindowObserver` uses the window's
    occlusion state for visibility and fits the window to the content with the top edge
    fixed, also on every opening;
  - hiding the panel window with `orderOut` desyncs MenuBarExtra → close it with
    `performClick` on the `NSStatusBarButton`;
  - windows opened from the panel must be brought to the front explicitly.
- UI testing: use real mouse events (CGEvent); an AXPress is not user-initiated, so macOS
  does not activate the app.
- DMG: `package-release.sh` builds it with hdiutil and lays the window out through Finder
  (osascript; needs Automation permission for Finder once). Finder positions are icon
  centres, but only after the window bounds are set; keep them in sync with
  `packaging/dmg-background.svg`. The disk image holds only FixStat.app, Applications and
  INSTALL.txt: the background is `Contents/Resources/DMGBackground.tiff` in the app (a
  `.background` folder shows where Finder displays hidden files, and moving it out of the
  window made the window scroll to a white area). No custom volume icon for the same
  reason. CI sets `FIXSTAT_DMG_LAYOUT=0` and uploads a DMG without the custom window.

## Battery history

- `BatteryHistoryStore` (library): append-only CSV in the data directory
  (`~/Library/Application Support/FixStat/`, override with `--data-dir DIR`):
  `battery-samples.csv` one line per minute, pruned to 30 days daily;
  `battery-health.csv` one line per day, kept.
- `HistoryView`: ranges 1 h / 3 h / 6 h / 12 h / 1 d / 7 d / 30 d; raw minute samples up to
  6 h, then buckets (≤ ~360 points); reloads every minute while open; hover shows a rule and
  a value card; CSV/JSON export. The sensor report also includes the daily health history.
  Ranges, summary, export and axis helpers are in `HistoryData` / `HistoryRange` (core);
  the AppKit window (`LegacyHistory`) draws the charts itself (`TimeChartView`), since
  Swift Charts needs macOS 13.

## Diagnostics tools (Tools menu)

- SSD: NVMe SMART via the NVMeSMARTLib CFPlugIn (no root); ATA SMART of AHCI / SATA drives
  (`ata.c`, the public ATASMARTLib CFPlugIn on IOBlockStorageDevice with "SMART Capable":
  only IDENTIFY / READ DATA / READ THRESHOLDS / RETURN STATUS, never enable or self-test; on a
  failure it retries once and tries the parent service, and every step's IOKit code is shown,
  e.g. `kIOReturnIOError` 0xe00002ca on an SD0128F that DriveDx reads, fixed by IDENTIFY first)
  → `ATAHealth`; Apple's SanDisk SSDs ("APPLE SSD SD…"): 174 / 175 = host reads / writes in
  MiB; Apple's Samsung (SM…) and SanDisk (SD…) AHCI SSDs: 173 raw = erase counts (average, maximum,
  minimum 16-bit words), life = 173 normalized − its threshold 100 (matches DriveDx on 9 of 11 bench
  drives; 169 stays at 100 on SanDisk, 232–253 on Samsung). Life is read only for a known family
  (`ATAHealth.Family`: Apple AHCI 173, Samsung 177, WD 230 raw byte 1 = % used, Phison 231 RAW = life
  left (normalized = used), Silicon Motion / Kingston UV400 231 normalized, Crucial 202, Intel 233); the
  same ids mean different things per vendor (WD 169 = bad blocks read "100 %", Phison 231 normalized
  read "3 %"), so an unknown SSD gets no percentage but "life not known for this model" and its
  evidence. Erase counts per family (WD 166 / 168 / 173, Phison 244 / 245, SMI 206 / 207 / 208,
  Samsung 177 raw). Hard disks (`ATAHealth.rotational`, set by the reader from "Medium Type"): no life percentage;
  head load / unload cycles (193) with the drive's own normalized rating (≤ 10 of 100 = mechanical wear finding: a
  Toshiba MK5065GSXF at 1,245,120 cycles read 1), start / stop (4), spin-up retries (10, any = finding), shock sensor  <!-- privacy:allow (model number) -->
  (191), 192 named "emergency head retracts", hard disk names for 2 – 10 / 220 – 254, "Disk health is good.".
  Headline `ATAHealth.hardDiskRating`: the lowest of the drive's own normalized values of 193 / 9 / 222 / 240 / 4 /
  5 / 196 out of 100 (200-based when current or worst is above 100, and WD's 193), with the attribute named.
  From 2026-11 bench drives cross-checked with DriveDx (the owner wants the vendor's
  own value, not DriveDx's: SD0128F differs on purpose);
  every internal ATA drive is read (`ATADrive`, e.g. a Fusion Drive's hard disk). External drives
  (`ATADrive.readExternal`, `SSDInfo.externalDrives`; "External drives" in the SSD window, PDF / CSV):
  every block storage device with location "External" and media (disk images left out), with its USB
  device (bridge VID / PID, chip vendor from the VID, link speed); macOS 27's own USB mass storage driver
  passes ATA SMART through a USB–SATA bridge (ASMedia ASM1153E + Samsung 870 EVO: same ATASMARTLib
  path, no driver). USB–NVMe bridges / sticks report no "SMART Capable" (said so, I/O errors still
  counted); macOS 11 (Big Sur, MacBookAir6,1) passes no SMART through the same Ugreen / ASMedia box and
  UAS driver chain (no "SMART Capable"); macOS 26 passes it too (bench). Below `SSDText.usbSMARTKnownFrom` (26)
  the text says the adapter or the macOS version; 12 – 15 are not known yet. External NVMe drives with "NVMe SMART Capable" are read through NVMeSMARTLib like the
  internal SSD (`FSNVMeReadSMARTLog(device, …)`; untested on a real Thunderbolt enclosure). Older macOS
  untested. `StorageLocation`: external = location "External" or behind a Thunderbolt PCIe tunnel
  (`IOPCITunnelled` above it: Thunderbolt NVMe can report "Internal"); the internal SSD, its NVMe
  controller and its SMART are taken from the internal block device, never the first one found. Samsung SATA
  SSDs report the temperature only in 190 (airflow). `StorageWatcher` (IOKit match / terminate
  notifications on IOBlockStorageDevice, 1.5 s debounce) refreshes the window when a drive comes or
  goes. `-FixStatSampleExternalDrive YES` adds a SATA SSD behind a JMicron bridge and an NVMe SSD
  behind a Realtek bridge without SMART. Health % =
  100 − NVMe percentage used, or the normalized value of the first ATA life attribute
  (231, 169, 233, 177, 202, 173; vendor specific, to be confirmed with bench recordings). Startup
  volume space from `URLResourceValues` (important-usage capacity, like Finder).
  `-FixStatSampleATA YES` shows a made-up AHCI SSD + hard disk. TRIM: `ATAHealth.trimEnabled` from `IOStorageFeatures.Unmap`
  below internal solid state ATA drives; macOS enables it only for Apple SSDs (an iMac18,3 Kingston A400 had
  none) → finding with `trimforce enable`. Endurance left = written × (100 − used) / used, only from 5 % used
  (1 % steps). Unsafe shutdowns ≥ 30 % of power cycles and ≥ 50 → power-loss finding (bench: Apple NVMe
  14 %, WD 24 %, Kingston in a USB box 49 %, Apacer 82 %). Write amplification is not shown: WD counts SLC
  and TLC NAND writes separately (both ≈ 3× host writes), so the meaning is unclear. Read / write errors and
  retries since startup from the IOBlockStorageDriver `Statistics` (`DiskIOStatistics`, no
  SMART, no root) for every drive. Write–verify stress test on
  free space (`SSDStressTest`, keeps 10 GB free, speeds from per-block I/O time).
- Full SSD test: `fixstat-diskscan` (in `Contents/MacOS`) reads `/dev/rdiskN` read-only
  (O_RDONLY + F_NOCACHE, 8 MiB chunks, 256 KB re-probe on errors) and writes JSON lines
  that `SurfaceScanResult` parses; then the write–verify test runs on free space.
  - Started as `/usr/bin/sudo -A` with an osascript askpass, **as a child of FixStat**, so
    TCC attributes the raw-disk access to FixStat and its Full Disk Access applies.
    `osascript … with administrator privileges` starts the command through a system
    trampoline instead: EPERM on `/dev/rdisk0` even with Full Disk Access.
  - The askpass prompt is embedded as an AppleScript literal (`system attribute` decodes
    environment variables as Mac Roman → garbled Turkish).
  - Full Disk Access check: open `/Library/Application Support/com.apple.TCC/TCC.db` (10.14+;
    10.13 has no Full Disk Access, the check passes).
    Ad-hoc signed rebuilds lose the grant; toggle FixStat off/on in System Settings.
- Panic / shutdown history: `.panic` / panic `.ips` in DiagnosticReports (file names
  contain the computer name — never show them); "Previous shutdown cause" from
  `/usr/bin/log` (zsh has a `log` builtin — always use the full path). Code meanings are
  community knowledge, labeled as such.
  Intel T2 Macs may keep a macOS panic only in `DiagnosticReports/ProxiedDevice-Bridge` (the T2's copy, `caused_by`
  "macos": its `panicString` says only "macOS panic detected", the panic is `macOSPanicString`); a T2 panic of its
  own is area "t2". The same panic kept twice (macOS + T2, within 10 min) counts once. The area is guessed from the
  text before Intel's "loaded kexts:" list (IONVMeFamily there made every Intel panic "SSD"). Single-bit errors
  (`PanicReport.flippedBits`): a freed element "modified after free" by a one-bit value, or an Intel kernel trap
  register holding an address one bit from a canonical kernel address (0xff7fff95… for 0xffffff95…); arm64 dumps
  are not judged (signed pointers). Two or more such panics = memory fault suspected (a customer MacBookPro16,1:
  five panics in five processes, bits 55 / 55 / 48). `-FixStatPanicDirectory PATH` adds a copied folder.
  `shutdown_stall` reports (binary; `spindump -i FILE -o OUT` reads them without root) are written by healthy Macs
  too (this M1, Wi-Fi driver among the last processes) and are not used.
- Originality check: `SensorMaps/parts.json` (known-genuine reference values) +
  evidence rules in `PartCheck`; verdicts consistent / suspicious / unknown, never "proof".
  Clone gauge fingerprint (`PartCheck.cloneLifetimes`): aftermarket packs of four Intel MacBook Pros
  (13,1 / 14,1 / 14,2 / 14,3) carried the same frozen lifetime record (28160 h, 27.3 °C,
  `TimeAtHighSoc`, the whole `Raw` block); a genuine gauge keeps counting.
  Pack made = `ManufactureDate` (Apple Silicon, T2 Intel): six ASCII digits read least significant byte first
  = YYMMDD, year from 1992 (13 bench packs, each before its gauge started counting). `TotalOperatingTime` does
  not count in shipping mode / disconnected (this M1: 3.9 of 6 years), so it is a lower bound only. Pack made
  (else operating time) more than a year before the model year = used pack or made-up record; operating time
  longer than the pack exists (+ 30 days) = made-up record. Genuine Apple Silicon gauges take 16.000 `TemperatureSamples` per operating hour (M1 – M5);
  another ratio = a record not kept by a genuine gauge (Intel gauges publish no sample count).
  macOS' own condition comes from `system_profiler SPPowerDataType -json`.
- Sleep / wake (`SleepAnalysis`, `SleepView`): parses `pmset -g log` (about a week; lines
  are "date +zone Domain(20 cols)\tmessage"; Sleep lines end with the time asleep, charge
  in "(Charge:N%)") and `pmset -g` ("sleep prevented by …"). Drain while asleep = charge
  lost between sleep and the next (dark) wake on battery, sleeps ≥ 30 min. Assertion
  holders are ranked by their longest assertion (they overlap, so sums are meaningless).
- Drain while shut down (`OffStateDrain`): from the log, the last "Charge: N" before a
  shutdown and the first after the boot (wtmp boot / shutdown records via
  `getutxent_wtmp`; `kern.boottime` is not reliable after hibernation); measured by
  `OffStateRecorder`, which saves the gauge's remaining mAh on
  `NSWorkspace.willPowerOffNotification` (also sent for logout: only kept if a boot follows)
  and reads it at the next launch within 15 min of the boot. mAh per hour = mA while off.
  Log-based periods are only flagged with ≥ 3 points of drop (whole percentages).
- Drain detective (`DrainDetective.swift`, `DrainRecorder`, `DrainText`; Sleep window and PDF):
  `GaugeSnapshot` (remaining mAh, per-cell `Qmax` and `DOD0` from `BatteryData`) saved on
  `willSleep` / read on `didWake` (`drain-segments.json`, last 60), and around shutdowns by
  `OffStateRecorder` (`PowerOffMark.gauge`). Only segments ≥ 1 h on battery count. Cells are in
  series, so a load drains every cell alike: when the gauge took a new open-circuit
  measurement (DOD0 changed), loss per cell = ΔDOD0 / 16384 × Qmax, and a cell losing more than
  the others self-discharges (unless it was the highest charged one: balancing). Verdict:
  dark wakes (> 2 / h or > 10 % awake) → software; a self-discharging cell → battery; high
  drain without wakes → hardware, `alwaysOn` when shutdowns drain too (G3H / AON) or only
  asleep (sleep rails). Rough levels until reference values exist: asleep 20 / 50 mA, shut
  down 10 / 30 mA. `-FixStatSampleDrain YES` adds a made-up night.
- Model references (`ModelReferences` in MacSensors, `SensorMaps/model-reference.json`): written by the lab merge,
  rebuilt from every healthy record each time (one value per Mac, its latest record that has it; untagged records of
  one Mac grouped by battery / SSD identity and cycles within 40; a Mac with any faulty / liquid / repaired record is
  left out): idle / load temperature per group, idle display-off power (on battery, else charging ≤ 500 mA, no
  external display, CPU < 25 % busy), CPU load power, cooling °C/W, die above heatsink, idle rail amps, off-state
  drain, each as n / median / low / high. FixStat judges against them from `ReferenceStat.minimumRecords` (3) Macs.
  Used by: the stress test's cooling (`StressTestResult.coolingDegreesPerWatt`: 8 idle seconds first, then the
  hottest CPU sensor's rise to the last 20 s per watt of CPU power from `CPUPowerSampler`; CPU-only loads only —
  with the GPU loaded an M1 Air read 9.7 °C/W at 3.9 W; worse than the healthy high + 20 % = finding) and the idle
  power test (references win over power-reference.json from 3 Macs; rails averaged during the measurement, a rail
  above max(1.5 × healthy high, high + 30 mA) = finding; charging > 500 mA or an external display = not judged).
  Loopback: Hann-windowed Goertzel, and a speaker 35 dB below the other counts as not heard (leak, not sound).
- Idle power, display off (`IdlePowerRunner`, `DisplayPower`, `PowerReference`; in the drain
  detective): brightness 0 through DisplayServices (private) or the IODisplay brightness
  parameter, restored on every way out (also at the next launch after a crash, from the
  `idlePower.savedBrightness` default); display sleep only as fallback (the internal trackpad
  or a touch wakes a sleeping display). 45 s settle, 90 s mean of the SMC's `PSTR` (total
  system power, every second); the gauge's power (only every ~30 s) as fallback. Compared
  with `SensorMaps/power-reference.json` (bench values per model, merged from bench recordings):
  elevated above max(125 % of the highest, median + 0.5 W).
- Capacity test runs can go to 0 %: samples are appended to `capacity-run.jsonl` in the data
  directory and recovered at the next launch if the Mac turned off (above 5 % that is an
  "unexpected shutdown" finding: the pack could not deliver what the gauge showed); a wake
  during the run ends it (low-battery sleep at ≤ 10 %).
- Unexpected shutdown notification (`UnexpectedShutdown`): at launch within an hour of a boot
  that had no wtmp shutdown record, no panic and no power-button cause, while the log's last
  charge was above 5 % (or the shutdown cause is battery related); once per boot.
- Capacity test (`CapacityResult`, `CapacityTestView`): discharge under a steady load to a
  stop level; delivered mAh / Wh integrated from the gauge's Voltage × Amperage every 5 s;
  compared with the displayed % drop (extrapolated capacity vs. AppleRawMaxCapacity) and
  with the drop of AppleRawCurrentCapacity (gauge agreement); DC pack resistance from the
  load step (Amperage is averaged, so ≥ 60 s after the load starts; shown only, no
  threshold yet); cell spread under load.
- Overheating (`ThermalHistory`, core; device card health row + "Overheating" list, PDF): thermalmonitord logs
  every thermal pressure change as "mTPL = N" (0 nominal, 1 moderate, 2 heavy, 3 trapping, 4 sleeping), read with
  `/usr/bin/log show --last 7d --style compact` (≈ 3 s, no root); `pmset -g log` "Thermal Emergency" sleeps. A
  level holds until the next change but stops at a sleep ("Entering Sleep", 5 s tolerance: pmset logs whole
  seconds and wrote this M1's forced dark-wake sleep before its level 4). Attention: ≥ 60 s heavy or worse, a
  forced sleep or level 4. Episodes < 60 s apart merge.
- Pairing and parts (`PairingTraces`, core; device card in both interfaces and the PDF): Touch ID from
  LocalAuthentication `canEvaluatePolicy` without a prompt (−7 not enrolled = the sensor answers; unusable on a
  model that has it = unpaired after a board / Touch ID swap, or sensor / cable), True Tone from CoreBrightness'
  `CBTrueToneClient` (`supported` / `available`, private, via the ObjC runtime: supported but not available =
  an unpaired display or the light sensor), the built-in camera (AVCapture transport 'bltn' only), the ambient
  light sensor and the lid angle sensor, each against the model (Touch ID: Apple Silicon notebooks, Intel Air
  2018 – 2020 and Touch Bar MacBook Pros; True Tone: Apple Silicon with a display, Intel MBP 2018+, Air 2019 /
  2020, iMac 2020).
- Display identity (`DisplayIdentity` in MacSensors, `sensordump --display`, lab dump "display identity"):
  Apple Silicon: the internal `AppleCLCD2` (below `disp0`) publishes `Panel_ID`, read from the panel's own memory:
  "+"-separated fields, on the M1 Air 8 (field 0 = 17-character panel serial, a `PROD` field, revision / module
  fields), and `DisplayAttributes.ProductAttributes` (`ManufacturerID` 00-10-fa = Apple; `ProductID` holds ASCII,
  "92014A" on the M1 Air); the TCON from the device tree (`device_type` "tcon": Parade DP855 on the M1 Air, with
  `firmware-ver`). Intel: the EDID of `AppleBacklightDisplay` (vendor, product, week / year, 0xFE text = panel
  part). Dumps keep the panel serial's first 7 characters (maker + presumably date code) and the first 4 of other
  identifying fields. Field meanings, an aftermarket panel and a swapped display are not recorded yet; FixStat
  judges nothing from it so far.
- Device card (`DeviceInfo`, `DeviceInfoView`): `system_profiler SPHardwareDataType -json`
  (part number `model_number`, `boot_rom_version`, `activation_lock_status`; serial masked,
  platform UUID / provisioning UDID never read), `profiles status -type enrollment`
  (DEP / MDM), `csrutil status`, `fdesetup status`, `gpu-core-count` of AGXAccelerator —
  all without root. Loaded on demand (`Monitor.loadDeviceInfo`).
- Hardware check (`HardwareCheckView`, model `HardwareCheck`): keyboard (layout from
  `KeyboardLayout` + legends from the current input source via `UCKeyTranslate`, ANSI/ISO
  from `KBGetLayoutType`; key codes of new function-row keys and NX media keys are mapped
  to the F-key positions; keys macOS consumes — F3–F6, volume — only arrive through a
  HID-level `CGEvent` tap: active with Accessibility (blocks them during the test),
  listen-only with Input Monitoring), trackpad (raw contacts from the private
  MultitouchSupport framework via `dlopen` in `multitouch.c`, independent of the
  pointer → 16×10 surface grid; clicks assigned to 3×3 zones by the pressing finger /
  the centre of two fingers; force click / scroll / pinch, haptic pulses), display
  (full-screen colours on the built-in screen), Touch Bar (`TouchBarTester`: 32 touch cells
  and solid colours, shown full width through the private system-modal NSTouchBar class
  methods, falling back to the key window's bar; models in `HardwareProfile.touchBar`, with
  or without a physical Esc, and the keyboard layout drops the F-keys there;
  `-FixStatTouchBar withEscapeKey|withoutEscapeKey` pretends one), fans (`FanCheck` / `FanTestRunner`: CPU + GPU load
  for 90 s, every fan must follow its SMC target `F<n>Tg`; stalled or far below the target
  fails, and so does far above it for ≥ 15 s (> 1.5 × the target and ≥ 1 500 rpm above it:
  the SMC has lost control (a faulty fan or its drive circuit), e.g. a liquid-damaged MacBook Pro 13" M1 ran 7 500 rpm at target 0 —
  an open PWM line makes these fans run flat out; the live line says "far above the target");
  no target rise = no verdict; `-FixStatSimulateFans N` fakes fans on a fanless Mac),
  speakers (L/R tones, sweep; automatic check `SpeakerLoopback`: left 300 – 4,800 Hz and right 350 – 5,600 Hz tones
  heard by the built-in mic, found by frequency (Goertzel) against the room noise before them, so no timing:
  silent (< 10 dB), ≥ 15 dB quieter, 2nd + 3rd harmonics ≥ −12 dB at 0.5 – 1.5 kHz = distorts; needs the built-in
  speakers / mic and ≥ 40 % volume, unmuted; thresholds not yet tried on real speakers), microphone
  (level, record + play back), camera (preview, average luma; pixel test `PixelDefects`: 8 averaged full luma
  frames with the lens covered (≤ 24 mean; hot = 60 above the mean) and on a bright surface (≥ 90; dead = below
  45 % of its 16 × 16 block, ≤ 2-pixel groups, larger = dust), rows / columns 25 off both neighbours = line
  defect; the camera's own processing hides single bad pixels, so what is left is real), Wi-Fi (CoreWLAN; scan
  works without Location, names hidden), Bluetooth (`system_profiler` + CoreBluetooth
  scan), ports, lid. Tests fill in evidence and may mark passed; the technician's choice
  always wins. Page 2 of the PDF report when anything was marked.
  The logic behind the tests is in FixStatCore (`KeyEventTap`, `KeyLegend`,
  `TrackpadRecorder`, `TonePlayer` — a pre-rendered buffer, since AVAudioSourceNode needs
  10.15 —, `MicrophoneLevel`, `CameraCapture`, `LightTestRunner`, `WiFiLink`,
  `BluetoothScan`, `PortHistory`, `LidWatcher`); camera / microphone permission exists
  from 10.14 (`MediaPermission`). Both interfaces show the same test panes.
- Temperature sensors (`SensorFaultDetector` in MacSensors, `SensorCheckRunner` / `SensorCheckText`,
  `SensorCheckView` / `LegacySensorCheckPane`): watches every named, not ignored sensor for 60 s
  idle, or (default, "also under load") 20 s idle + 45 s CPU / GPU load, and flags open (≤ −20 °C; pattern-only matches ≤ −30 °C, since Apple Silicon PMU
  channels without an NTC read ≈ −22 °C), short (> 130 °C), no reading (−127 / missing, known
  sensors only: TC3C / TC4C do not exist on a dual-core Intel CPU), frozen (exactly constant
  ≥ 60 s while its group swung ≥ 3 °C) and too cold (< 10 °C while the board is ≥ 25 °C), each
  for ≥ 80 % of the samples (Intel SMCs answer −127 now and then). Not judged: CPU / GPU / SoC
  block dies (`soc.*`; M1 ANE / ISP read 30.0 while gated) and Apple Silicon `TV..` estimates.
  Under load: a CPU / GPU sensor that rose < 1.5 °C and < 20 % of its group's median rise
  (group median ≥ 6 °C) does not follow the load, at any map level (it reads plausibly, so it
  exists). Missing: board / chassis / battery sensors of this Mac's model entry that it does not
  publish (model entries only; CPU / GPU zones vary with binned chips and NAND channels with the
  SSD size; the M1 Air publishes the same 64 on macOS 13 and 26). Model / chip matches are
  "suspicious" (fail the item), pattern matches "unclear". Symptoms (idle samples only):
  fans ≥ 85 % of max with the CPU < 65 °C, Intel speed limit < 100 % below 80 °C, system share
  ≥ 25 % with user < 15 % (kernel_task); a fan far above its target is reported as out of the
  SMC's control (fan drive circuit), not as a sensor symptom. Recordings keep fan targets
  (`Sample.fanTargets`) and limits (`fanMinimum` / `fanMaximum`). Lab recordings: `sensormap faults FILE... [--break KEY]`
  (`--break` holds a sensor at its first value: a dead CPU zone was found on M1, M2 and Intel
  records; no false positives on the bench records so far; the Air 2014 / 2015 `TH0F` / `TH0R` read below zero on
  both units, so they are not taken as faults). Technician mode keeps flagged sensors visible
  with a warning. `-FixStatSampleSensorFault YES` turns the first SSD sensor into an open circuit and
  holds the first CPU sensor under load, `-FixStatSensorCheckSeconds N` shortens both phases.
- Ambient light (`AmbientLightSensor`, `als.c`; test logic `LightCheck`, UI
  `AmbientLightTest.swift`): Apple Silicon lux from the SPU ALS HID service (usage page
  0xFF00 / usage 4, no Product name, event type 12, field 12 << 16); T2 Macs from the USB
  sensor behind the T2 (`AppleUSBALSService`, HID sensor page 0x20 / usage 0x41, same event);
  Intel raw channels from AppleLMUController selector 0, and on 2016 / 2017 MacBook Pros
  without T2 (no LMU controller) from the SMC's `ALV0` (valid flag, gain, two BE 16-bit channels). Guided steps normal → covered → flashlight; the camera's
  average brightness confirms the flashlight, so "no light" (repeat) is told apart from
  "reads dark" (fail). "Automatic brightness" is readable only from the old
  com.apple.iokit.AmbientLightSensor preference; on recent macOS it lives in root-owned
  CoreBrightness preferences and is not shown.
- Ports (`PortReader`): `IOPort` services ("Port-USB-C@1": ConnectionActive,
  TransportsActive, Overcurrent Count, ConnectionCount), USB enumeration failures from
  `AppleUSBHostPort` `port-statistics`, devices below `UsbCPortNumber`, and
  AppleSmartBattery `PortControllerInfo[n-1]` (charging = active contract; short detect,
  PD hard reset, input FET and I²C error counters). `IOPortFeaturePowerIn.Active` stayed
  false while charging on M1 / macOS 26. Intel Macs publish no `IOPort`: the external ports
  come from the XHCI root hub ports instead (`UsbConnector` from ACPI _UPC: 0 / 3 Type-A,
  9 / 10 Type-C, 255 internal), USB 2 and USB 3 lanes paired in ACPI order per controller,
  devices by the root port they hang off, enumeration failures (MacBookAir6,1: HS01 / HS02 +
  SSP1 / SSP2; its `link-error-count` grew by hundreds with normal use, so it is not shown).
  Thunderbolt 3 Intel Macs (MacBookPro13,1 dump): a USB-C port has lanes on the PCH (USB 2) and
  the Thunderbolt controller (USB 3); lanes with the same `UsbCPortNumber` form one port (numbered
  like Apple's), unnumbered USB-C lanes join their controller's numbered ones in order, and on a
  notebook with numbered USB-C ports the ACPI Type-A root ports (HS04, never connected) are hidden.
  macOS 27 publishes no `UsbCPortNumber`: a device is tied to its USB-C port through the port's USB transport
  (`IOPortTransportStateUSB3` / `USB2` below "Port-USB-C@N" name the attached device's Vendor / Product ID; the
  topmost USB device above a service is matched, two ports with the same device → no port).
  Charging per port (`PortHistory.charging`, Apple Silicon): while exactly one port charges, the battery's contract
  (`activeProfile`, V / A / W), the most `SystemPowerIn` and port controller fault increases are kept for it; a port
  below 60 % (and 10 W) of another with the same adapter, 5 V only while the adapter offers more, or faults while
  charging is a finding. The stress test's `adapterDeficit` carries the delivered power, contract and rating (a
  contract held at 3 A below the adapter's rating = probably a 3 A cable).
  `PortHistory` keeps each device's fastest link per port: a device seen at ≥ 5 Gb/s elsewhere
  but ≤ 480 Mb/s on a port flags that port's USB 3 lane (Air 2014: USB-A 1). `-FixStatSampleUSBA YES` shows two made-up ports.
  USB drive speed (`USBVolumes`, `USBSpeedRunner`, `USBSpeedText`): mounted writable volumes are
  traced from their IOMedia up to the IOUSBHostDevice (and its port); the SSD write–verify test
  runs 256 MB on the drive's free space (64 MB reserve, no internal SMART); the same drive
  reading below 50 % of its best port, or any read / write error, flags that port. Results are
  session state (`MonitorCore.usbSpeedResults`) and part of the ports evidence.
  `-FixStatSampleUSBDrive YES` fakes a stick in USB-A 1 backed by a temporary folder.
  Real capacity (`CapacityCheck` / `CapacityCheckRunner`, SSD window "Real capacity", both interfaces): fills the free
  space of a mounted USB volume (64 MB reserve) with 1 GiB files (FAT32 limit) of a pattern seeded by each 8 MiB
  chunk's position, F_NOCACHE writes and reads, then reads everything back: the first bad chunk marks what a fake
  drive holds (used + intact). Never on the sample drive: it is a folder on the internal SSD.
- Lid: `IOPMrootDomain.AppleClamshellState` polled, plus the last `pmset -g log` sleep
  reason ("Clamshell Sleep") after a wake. Lid angle (`LidAngleSensor`): the SPU HID device "las"
  (0x05AC / 0x8104, sensor page 0x20, usage 0x8A; report 1 = usage 0x047F, 9 bits, 0 … 360°)
  on MacBook Air M2 / M3 and MacBook Pro M3 (dumps; not on M1, the 13" M2 MacBook Pro), and on the Intel
  MacBook Pro 16" 2019 (A2141, owner's screenshot: feature report, 1 – 131°, macOS reported the lid closed at 5°).
  Read by asking the sensor for a feature report (then an input report): the value the HID system
  last delivered lagged seconds behind the lid on a real Mac (all three ways answered on a
  MacBook Pro M3 and a MacBook Air M2). Read every display frame and eased (`AngleFollower`,
  ~60 ms) for the side view `NotebookSideScene` (core, CoreGraphics; the owner's vector designs of
  a 13" Air and a 14" Pro, 15" / 16" stretched; `LidAngleScene` / `NotebookSideView`), painted in
  the enclosure finish from `HousingColor` (device tree `chosen/housing-color`, last word = the
  CoreTypes `ECOLOR` number: 1 silver, 2 space gray, 3 gold, 7 midnight, 8 starlight, 9 space
  black, 11 sky blue; space gray confirmed on a MacBook Air M2). The angle at which macOS reports
  the lid closed and the range seen are evidence, and a lid that closed while the angle stayed
  within 20° is a finding. `-FixStatSampleLidAngle YES|N|missing` swings or holds a made-up lid,
  `-FixStatNotebookBody air13|air15|pro14|pro16|classic13|classic15|classic16` (classic = the 2016 – 2020 Intel
  Pro bodies, MacBookPro13,x – 16,x: the Pro design with two Thunderbolt ports on the left, small feet, no side vent) and `-FixStatHousingColor NAME` pick the drawing.
  Every MacBook with M2 or later has the sensor except the 13" MacBook Pro M2 (Mac14,7), and so does every
  A2141 (MacBookPro16,1 / 16,4) (owner;
  `LidAngleSensor.expected`): on those a sensor macOS does not show fails the test ("check the
  sensor in the hinge and its cable"; `-FixStatSampleLidAngle missing` pretends it). Whether an
  unplugged hinge sensor disappears or reads a fixed value is not known yet. No lid angle sensor
  on MacBookAir10,1.
- USB-C PD: the active profile is macOS' selection (`AdapterDetails.UsbHvcMenu` /
  `UsbHvcHvcIndex`); the port controller's RDO can lag (showed 5 V while charging at 20 V).

## Localization

- Apple String Catalog `App/Localizable.xcstrings`; development language English, plus
  Turkish. Follows the system language; no in-app language menu.
- No user-visible hard-coded strings; everything comes from the catalog. UI keys are the
  English source text, extracted by the compiler (`-emit-localized-strings`) and merged
  with `xcstringstool sync` in `build-app.sh`. Multi-argument strings use positional
  specifiers (`%1$@`) in every language.
- Sensor names: manual keys `sensor.<id base>` or `sensor.<id base>.n` (one `%lld`).
- Turkish values and sensor names live in `scripts/l10n_data.py`; `scripts/localize.py
  apply` writes them, `prune` removes stale keys, `check` fails on missing values, stale
  keys, mismatched specifiers or sensor ids without a key. `build-app.sh` runs `check`.
- Code that also runs before macOS 12 (FixStatCore, FixStatLegacy) uses `L("key", args…)`
  instead of `String(localized:)`, with the key exactly as the compiler would extract it
  (`%@` for strings, `%lld` for Int; no interpolation inside `L()`).
  `scripts/extract-strings.py` adds those keys to the catalog sync.
- Numbers, percentages, durations and units via `Format` (FormatStyle / `Measurement`,
  with NumberFormatter / MeasurementFormatter fallbacks before macOS 12), never
  hand-written format strings. Formatting follows the user's region, not the UI
  language; check English formatting with `-AppleLocale en_US`.
- CLI output (`sensordump`, `sensormap`) is English only.

## Build / run / check

```
swift build
swift test
.build/debug/sensordump [--json] [--raw] [--smc-all] [--hid-power] [--all] [--include-serial] [--rails] [--display]
scripts/build-app.sh            # → build/FixStat.app (ad-hoc signed; release = universal arm64 + x86_64)
scripts/package-release.sh      # → build/FixStat.dmg (drag-to-Applications window + INSTALL.txt) for Releases
scripts/make-artwork.sh         # App/AppIcon.svg → AppIcon.icns, packaging/dmg-background.svg → App/DMGBackground.tiff
open build/FixStat.app
# Render the panel, a Settings tab or the history window to PNG (no screen recording needed;
# NavigationSplitView windows such as --hardware do not render this way, use a screenshot):
build/FixStat.app/Contents/MacOS/FixStat --snapshot out.png [--technician] [--settings 0|1|2] \
    [--history [--range 0…6] --data-dir DIR] [--dark|--light] -AppleLanguages "(tr)" [-AppleLocale en_US]
# AppKit interface: panel or Settings tab to PNG (also under scripts/simulate-old-macos.sh … -- ARGS):
build/FixStat.app/Contents/MacOS/FixStat --legacy-ui --snapshot out.png [--technician] [--settings 0|1|2 [--scroll-end]] \
    [--max-height N] [--dark|--light]      # --max-height: as on a small screen (11" Air: 722)
build/FixStat.app/Contents/MacOS/FixStat --legacy-ui --snapshot out.png --tool device|history|details|crash|sleep|hardware \
    [--item keyboard…lid] [--wait SECONDS] [--range 0…6] [--start-test SECONDS] [--full]   # also stress|memory|ssd|capacity
    # --full: the whole scrolling document (use with --light: card backgrounds are not drawn)
# One checklist pane (README; --height N for a taller window): --check-item sensors [--sensor-check --wait 26 -FixStatSensorCheckSeconds 10
#   -FixStatSampleSensorFault YES]; live monitor: --live-window --wait 36 -FixStatLiveChannels "smc:PSTR,smc:PP0b,hid:Tp2i"
#   -FixStatLiveMarkAfter 14 (put a CPU load on the Mac after the marker for moving lines)
# Write the report (same as "Export report") and exit (also with --legacy-ui; under the
# Rosetta simulation give it time: SIM_WAIT=40 scripts/simulate-old-macos.sh … -- ARGS):
build/FixStat.app/Contents/MacOS/FixStat --export report.csv|report.json|report.pdf [--sample-check]
```

## Repository layout

```
.
├── CLAUDE.md                   this file
├── .githooks/pre-commit        privacy check hook
├── scripts/privacy-scan.sh     privacy scanner (--staged / --history / files)
├── scripts/build-app.sh        builds build/FixStat.app
├── scripts/package-release.sh  builds build/FixStat.dmg for GitHub Releases
├── packaging/INSTALL.txt       plain-text install notes (en + tr) shipped in the DMG
├── packaging/dmg-background.svg  DMG window background (arrow, en + tr hint)
├── scripts/localize.py         catalog apply / prune / check (+ l10n_data.py)
├── Package.swift               SPM: CMacSensors, MacSensors, sensordump, sensormap, fixstat-diskscan,
│                               FixStatCore, FixStatLegacy, FixStat, tests
├── Sources/CMacSensors/        C shims: read-only AppleSMC user client, private HID event API,
│                               NVMe SMART, MultitouchSupport contacts
├── Sources/MacSensors/         SMC, HID, battery, ports, system info, sensor map, history store, masking
├── Sources/sensordump/         CLI dump
├── Sources/sensormap/          load tests, report, map proposal
├── Sources/fixstat-diskscan/   read-only raw disk surface scan (full SSD test, runs as root)
├── Sources/FixStat/            SwiftUI menu bar app (macOS 14+) and main.swift
├── Sources/FixStatCore/        shared by both interfaces: MonitorCore, Pref, alerts, texts, Format
├── Sources/FixStatLegacy/      AppKit interface for macOS 10.13 – 13 (Swift 5 mode)
├── Tests/MacSensorsTests/      swift-testing unit tests
├── SensorMaps/sensor-map.json  sensor naming database
├── App/                        Info.plist, Localizable.xcstrings, AppIcon.svg / .icns, DMGBackground.tiff
├── examples/                   masked sample outputs per model
├── docs/screenshots/{en,tr}/   README screenshots (made with --snapshot)
└── design/                     early UI mockups (internal reference, Turkish)
```

## Documentation

- Model pages of the project site (`docs/models/`, `docs/sitemap.xml`): generated by `scripts/make-model-pages.py`
  from sensor-map.json, parts.json, the README's verified models table (names, chips, boards; extra names for
  parts-only models in the script) and the English sensor names of the catalog. Rerun after every merge.
- Guides of the project site (`docs/guides/`, Turkish `docs/guides/tr/`): texts and generator in `scripts/make-guides.py`
  (rerun after editing). They quote thresholds and menu names of the app (DrainReport, SensorCheck, FanCheck, PartCheck):
  keep them in sync. The site address is `SITE` in `make-model-pages.py`; both scripts write the sitemap from `docs/`.

- Keep `README.md` and `README.tr.md` in sync, including the verified models table.
  `README.zh-CN.md` is a short overview without the table: update it only when requirements, install steps,
  privacy or main features change.
  The same applies to `INSTALL.md` / `INSTALL.tr.md` and the bilingual
  `packaging/INSTALL.txt` (user-facing installation steps).
- Screenshots: English ones in README.md, Turkish ones in README.tr.md; check every
  screenshot by eye for serial numbers and user names before committing. The history
  screenshot uses synthetic sample data and is captioned as such.

## Roadmap

- Test the AppKit interface on real macOS 10.13 – 10.15 Intel Macs (so far: Big Sur on a
  MacBookAir6,1 and the Rosetta simulation).
- Verified sensor maps for more models, especially Apple Silicon after M1: their CPU / GPU
  die sensors are SMC keys (`Tp0x`, `Te0x`, `Tg0x` …) that the current patterns do not name.
- Confirm the ATA life attribute per vendor (Apple SM… / SD… / TS… AHCI SSDs) with bench recordings.
