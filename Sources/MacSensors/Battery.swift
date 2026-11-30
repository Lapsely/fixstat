import Foundation
import IOKit
import IOKit.ps

/// Power adapter as reported in `AdapterDetails`.
public struct AdapterInfo: Codable, Sendable, Equatable {
    /// Negotiated / rated adapter power in W.
    public var ratedWatts: Int?
    /// Negotiated voltage in mV.
    public var voltage: Int?
    /// Negotiated current limit in mA.
    public var current: Int?
    public var name: String?
    public var manufacturer: String?
    public var model: String?
    public var description: String?
    public var familyCode: Int?
    public var isWireless: Bool?
    public var firmwareVersion: String?
    public var hardwareVersion: String?
    /// Masked unless serial output is explicitly requested.
    public var serial: String?
}

/// Input power telemetry (`PowerTelemetryData`, Apple Silicon).
public struct PowerTelemetry: Codable, Sendable, Equatable {
    /// Power drawn from the adapter in mW — what the adapter actually delivers.
    public var systemPowerIn: Int?
    /// Input voltage in mV.
    public var systemVoltageIn: Int?
    /// Input current in mA.
    public var systemCurrentIn: Int?
    /// `SystemLoad` as reported, in mW. Observed to equal SystemPowerIn − BatteryPower.
    public var systemLoad: Int?
    /// `BatteryPower` as reported, in mW. Observed negative both while charging
    /// and discharging (M1, macOS 26) — do not rely on its sign; use
    /// `BatteryInfo.batteryPowerWatts` (voltage × signed amperage) instead.
    public var batteryPower: Int?
    /// Adapter efficiency loss in mW.
    public var adapterEfficiencyLoss: Int?
}

/// Charger state (`ChargerData`).
public struct ChargerInfo: Codable, Sendable, Equatable {
    /// Requested charging current in mA.
    public var chargingCurrent: Int?
    /// Requested charging voltage in mV.
    public var chargingVoltage: Int?
    /// Bit field; Apple does not document the bits. 0 = charging normally.
    public var notChargingReason: Int?
    public var slowChargingReason: Int?
    public var chargerInhibitReason: Int?
    /// As reported (`TimeChargingThermallyLimited`).
    public var timeChargingThermallyLimited: Int?
    public var vacVoltageLimit: Int?
}

/// What the gauge recorded over the life of the pack (`BatteryData.LifetimeData`).
public struct BatteryLifetime: Codable, Sendable, Equatable {
    /// Hours.
    public var totalOperatingTime: Int? = nil
    /// °C
    public var maximumTemperature: Double? = nil
    public var minimumTemperature: Double? = nil
    public var averageTemperature: Double? = nil
    /// mA
    public var maximumChargeCurrent: Int? = nil
    /// mA (negative)
    public var maximumDischargeCurrent: Int? = nil
    /// mV
    public var maximumPackVoltage: Int? = nil
    public var minimumPackVoltage: Int? = nil
    /// `TimeAtHighSoc` as hex (an undocumented counter block; part of the clone fingerprint).
    public var timeAtHighSoc: String? = nil
    /// Temperature readings taken over the pack's life (Apple Silicon gauges sample 16 times an hour).
    public var temperatureSamples: Int? = nil

    /// Years the gauge has counted. It counts while the Mac is off too, but not while the pack sits
    /// in shipping mode or is disconnected, so it can be far below the pack's age (this M1 Air: 3.9
    /// years of a pack made in October 2020); `BatteryIdentity.manufactureDate` is the age.
    public var operatingYears: Double? {
        totalOperatingTime.flatMap { $0 > 0 ? Double($0) / (24 * 365.25) : nil }
    }

    /// Reads `LifetimeData`. The temperature unit differs per gauge: the maximum and minimum are
    /// tenths of a degree on some (M1, Mac14,7, Intel: 456 = 45.6 °C) and whole degrees on others
    /// (Mac14,2, Mac15,x, Mac16,1, Mac17,3: 54 = 54 °C); the average is in tenths everywhere. A pack
    /// is never hotter than 100 °C and its lifetime maximum is never below 10 °C, so the maximum
    /// tells the unit. Values outside what a pack can see (an average of 0.1 °C on Intel gauges, a
    /// wrapped negative one on MacBookPro17,1) are left out.
    public static func parse(_ life: [String: Any]) -> BatteryLifetime {
        let maxRaw = life.int("MaximumTemperature")
        let scale = (maxRaw ?? 101) > 100 ? 10.0 : 1.0
        func plausible(_ value: Double?, _ range: ClosedRange<Double>) -> Double? {
            value.flatMap { range.contains($0) ? $0 : nil }
        }
        return BatteryLifetime(
            totalOperatingTime: life.int("TotalOperatingTime"),
            maximumTemperature: plausible(maxRaw.map { Double($0) / scale }, 10...100),
            minimumTemperature: plausible(life.int("MinimumTemperature").map { Double($0) / scale }, -40...50),
            averageTemperature: plausible(life.int("AverageTemperature").map { Double($0) / 10 }, 5...60),
            maximumChargeCurrent: life.int("MaximumChargeCurrent"),
            maximumDischargeCurrent: life.int("MaximumDischargeCurrent"),
            maximumPackVoltage: life.int("MaximumPackVoltage"),
            minimumPackVoltage: life.int("MinimumPackVoltage"),
            timeAtHighSoc: (life["TimeAtHighSoc"] as? Data).map { $0.map { String(format: "%02x", $0) }.joined() },
            temperatureSamples: life.int("TemperatureSamples")
        )
    }
}

/// Pack identification that is not a serial number.
public struct BatteryIdentity: Codable, Sendable, Equatable {
    /// Gauge chemistry id (`BatteryData.ChemID`).
    public var chemistryID: Int?
    /// Text fields found in `ManufacturerData` (e.g. lot codes and the cell maker, "ATL").
    public var manufacturerStrings: [String]
    /// Gauge data flash write count.
    public var dataFlashWriteCount: Int?
    /// When the pack was made (`ManufactureDate`; Apple Silicon and T2 Intel MacBooks).
    public var manufactureDate: Date? = nil

    /// `ManufactureDate` holds six ASCII digits, least significant byte first: read backwards they
    /// are YYMMDD with the year counted from 1992 (57381605159475 = ASCII "402123" → "321204" →
    /// 4 December 2024, a MacBook Air M4).
    /// Checked on 13 bench packs from 2019 to 2025: each date lies before the day its gauge started
    /// counting, mostly by a few weeks. nil for anything else (older Intel gauges publish no date).
    public static func manufactureDate(_ value: Int) -> Date? {
        guard value > 0 else { return nil }
        var bytes: [UInt8] = []
        var v = value
        while v > 0 { bytes.append(UInt8(v & 0xff)); v >>= 8 }
        // `bytes` is least significant first, which is the reading order.
        let text = String(decoding: bytes, as: UTF8.self)
        guard text.count == 6, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let digits = text.compactMap { Int(String($0)) }
        let year = 1992 + digits[0] * 10 + digits[1], month = digits[2] * 10 + digits[3], day = digits[4] * 10 + digits[5]
        guard (2005...2100).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    /// Length-prefixed text fields (2…16 letters, digits, space or dash) in the
    /// manufacturer data block. Single bytes are not treated as text.
    public static func strings(in data: Data) -> [String] {
        let bytes = [UInt8](data)
        var result: [String] = []
        var index = 0
        while index < bytes.count {
            let length = Int(bytes[index])
            if (2...16).contains(length), index + length < bytes.count {
                let slice = bytes[(index + 1)...(index + length)]
                let allowed: (UInt8) -> Bool = { byte in
                    (0x30...0x39).contains(byte) || (0x41...0x5a).contains(byte)
                        || (0x61...0x7a).contains(byte) || byte == 0x20 || byte == 0x2d
                }
                if slice.allSatisfy(allowed) {
                    result.append(String(decoding: slice, as: UTF8.self))
                    index += length + 1
                    continue
                }
            }
            index += 1
        }
        return result
    }
}

/// Snapshot of `AppleSmartBattery`.
/// What macOS' power source API says about charging (`IOPSCopyPowerSourcesInfo`): the documented
/// reasons, besides the gauge's undocumented `NotChargingReason` bits.
public struct PowerSourceState: Codable, Sendable, Equatable {
    /// `Is Charged`: on the adapter and full (macOS counts ≥ 95 % without charging as charged).
    public var isCharged: Bool?
    /// `Is Finishing Charge`: topping off after reaching 100 %.
    public var isFinishingCharge: Bool?
    /// `BatteryFailureModes`: what the pack reports as failed ("Charge Over-Temperature",
    /// "Charge FET", "Cell Imbalance", "Open Thermistor", …); any of them can stop charging.
    public var failureModes: [String] = []
    /// `BatteryHealthCondition` ("Check Battery", "Permanent Battery Failure").
    public var healthCondition: String?

    public init(isCharged: Bool? = nil, isFinishingCharge: Bool? = nil, failureModes: [String] = [], healthCondition: String? = nil) {
        self.isCharged = isCharged
        self.isFinishingCharge = isFinishingCharge
        self.failureModes = failureModes
        self.healthCondition = healthCondition
    }

    /// The internal battery's entry.
    public static func read() -> PowerSourceState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d["Type"] as? String == "InternalBattery" else { continue }
            return PowerSourceState(isCharged: (d["Is Charged"] as? NSNumber)?.boolValue,
                                    isFinishingCharge: (d["Is Finishing Charge"] as? NSNumber)?.boolValue,
                                    failureModes: d["BatteryFailureModes"] as? [String] ?? [],
                                    healthCondition: d["BatteryHealthCondition"] as? String)
        }
        return nil
    }
}

public struct BatteryInfo: Codable, Sendable, Equatable {
    public var gaugeDeviceName: String?
    public var cycleCount: Int?
    public var designCycleCount: Int?
    /// mAh
    public var designCapacity: Int?
    /// mAh, `AppleRawMaxCapacity` (gauge FCC)
    public var rawMaxCapacity: Int?
    /// mAh, `AppleRawCurrentCapacity` (gauge RM)
    public var rawCurrentCapacity: Int?
    /// mAh, `NominalChargeCapacity`
    public var nominalChargeCapacity: Int?
    /// User-visible state of charge in %.
    public var stateOfCharge: Double?
    /// rawMaxCapacity / designCapacity in %.
    public var healthPercent: Double?
    /// nominalChargeCapacity / designCapacity in % (closer to what macOS shows).
    public var nominalHealthPercent: Double?
    /// °C
    public var temperature: Double?
    /// °C, `VirtualTemperature`
    public var virtualTemperature: Double?
    /// mV
    public var voltage: Int?
    /// mA, positive = charging, negative = discharging.
    public var amperage: Int?
    /// mA
    public var instantAmperage: Int?
    /// Battery power in W (voltage × amperage), positive = charging.
    public var batteryPowerWatts: Double?
    /// Power consumed by the system in W. On AC: input − battery power −
    /// adapter loss; on battery: the discharge power.
    public var systemPowerWatts: Double?
    public var isCharging: Bool?
    public var externalConnected: Bool?
    public var fullyCharged: Bool?
    /// Minutes, `AvgTimeToFull` (nil when not applicable).
    public var timeToFull: Int?
    /// Minutes, `AvgTimeToEmpty` (nil when not applicable).
    public var timeToEmpty: Int?
    /// Minutes, `TimeRemaining` as reported.
    public var timeRemaining: Int?
    /// mV per cell (`BatteryData.CellVoltage`).
    public var cellVoltages: [Int]?
    /// max − min cell voltage in mV.
    public var cellImbalance: Int?
    /// mAh per cell (`BatteryData.Qmax`).
    public var cellQmax: [Int]?
    /// Weighted cell resistance per cell (`BatteryData.WeightedRa`), gauge units.
    /// Relative differences between cells matter; the absolute unit is not documented.
    public var cellResistance: [Int]?
    /// Number of per-cell resistance tables (`BatteryData.RaTableRaw`). Intel gauges publish these
    /// learned tables but no `WeightedRa`.
    public var cellResistanceTables: Int?
    /// Gauge-internal state of charge in % (`BatteryData.StateOfCharge`).
    public var gaugeStateOfCharge: Int?
    public var permanentFailureStatus: Int?
    public var cellDisconnectCount: Int?
    public var adapter: AdapterInfo?
    public var powerTelemetry: PowerTelemetry?
    public var charger: ChargerInfo?
    public var powerDelivery: PowerDeliveryInfo?
    public var lifetime: BatteryLifetime?
    /// Lowest and highest charge (%) the gauge saw today (`DailyMinSoc` / `DailyMaxSoc`, Apple Silicon).
    public var dailyMinSoc: Int?
    public var dailyMaxSoc: Int?
    /// macOS' power source view of charging (not part of the registry; set by `read`).
    public var powerSource: PowerSourceState?
    /// Cycle count at which the gauge last measured the cell capacities
    /// (`LifetimeData.CycleCountLastQmax`; Apple Silicon only).
    public var cycleCountLastQmax: Int?
    public var identity: BatteryIdentity?
    /// Pack serial number; masked unless serial output is explicitly requested.
    public var serial: String?
}

public enum BatteryReader {
    static let registryClass = "AppleSmartBattery"

    /// The raw registry properties of the battery, or nil if the Mac has none. Where the gauge
    /// data lives in child nodes (macOS 27), their properties are added under
    /// `AppleSmartBatteryPack` / `AppleSmartBatteryBanks` so raw dumps keep them.
    public static func rawProperties() -> [String: Any]? {
        guard let nodes = registryNodes() else { return nil }
        var props = nodes.top
        if let pack = nodes.pack { props[packKey] = pack }
        if !nodes.banks.isEmpty { props[banksKey] = nodes.banks }
        return props
    }

    /// The battery's properties in the classic layout (everything on `AppleSmartBattery`),
    /// whichever layout this macOS publishes.
    public static func properties() -> [String: Any]? {
        guard let nodes = registryNodes() else { return nil }
        return merged(nodes.top, pack: nodes.pack, banks: nodes.banks)
    }

    public static func read(includeSerial: Bool = false) -> BatteryInfo? {
        guard let props = properties() else { return nil }
        var info = parse(props, includeSerial: includeSerial)
        info.powerSource = PowerSourceState.read()
        return info
    }

    static let packKey = "AppleSmartBatteryPack"
    static let banksKey = "AppleSmartBatteryBanks"

    private static func registryNodes() -> (top: [String: Any], pack: [String: Any]?, banks: [[String: Any]])? {
        let service = IOServiceGetMatchingService(ioMainPort, IOServiceMatching(registryClass))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        guard let top = Registry.properties(of: service) else { return nil }
        let pack = Registry.descendants(of: service, className: "AppleSmartBatteryPack").first
        let banks = Registry.descendants(of: service, className: "AppleSmartBatteryBank")
        return (top, pack, banks)
    }

    /// Top-level keys that macOS 27 moved into the pack's (or the battery's own) `BatteryData`.
    static let movedTopLevelKeys = [
        "DesignCapacity", "AppleRawMaxCapacity", "AppleRawCurrentCapacity", "NominalChargeCapacity",
        "Temperature", "VirtualTemperature", "PermanentFailureStatus", "BatteryCellDisconnectCount",
    ]
    /// Per-cell `BatteryData` arrays that macOS 27 split into one value per bank.
    static let perCellKeys = ["CellVoltage", "Qmax", "WeightedRa", "DOD0", "PresentDOD"]

    /// Fills what the classic layout has but `top` lacks from the macOS 27 child nodes:
    /// pack `BatteryData` → `BatteryData` and the moved top-level keys, bank values (ordered by
    /// `BankID`) → the per-cell arrays. Values already present are never replaced, so on a
    /// macOS that still publishes the classic layout nothing changes.
    static func merged(_ top: [String: Any], pack: [String: Any]?, banks: [[String: Any]]) -> [String: Any] {
        var props = top
        var data = top.dict("BatteryData") ?? [:]
        if let packData = pack?.dict("BatteryData") {
            for (key, value) in packData where data[key] == nil { data[key] = value }
        }
        let bankData = banks
            .sorted { ($0.int("BankID") ?? 0) < ($1.int("BankID") ?? 0) }
            .compactMap { $0.dict("BatteryData") }
        if !bankData.isEmpty {
            for key in perCellKeys where data[key] == nil {
                let values = bankData.compactMap { $0.int(key) }
                if values.count == bankData.count { data[key] = values.map { NSNumber(value: $0) } }
            }
        }
        // M1 on macOS 27: the gauge's time-at-high-charge counters sit in each bank's own LifetimeData
        // (all alike), not in the pack's.
        if data["TimeAtHighSoc"] == nil,
           let block = bankData.first?.dict("LifetimeData")?["TimeAtHighSoc"] ?? bankData.first?["TimeAtHighSoc"] {
            data["TimeAtHighSoc"] = block
        }
        for key in movedTopLevelKeys where props[key] == nil {
            if let value = data[key] { props[key] = value }
        }
        if !data.isEmpty { props["BatteryData"] = data }
        return props
    }

    /// Sentinel used by the gauge for "not available" time values.
    static let unavailableTime = 65535

    public static func parse(_ props: [String: Any], includeSerial: Bool) -> BatteryInfo {
        var info = BatteryInfo()
        let data = props.dict("BatteryData") ?? [:]

        info.gaugeDeviceName = props.string("DeviceName")
        info.cycleCount = props.int("CycleCount")
        info.designCycleCount = props.int("DesignCycleCount9C")
        info.designCapacity = props.int("DesignCapacity")
        info.rawMaxCapacity = props.int("AppleRawMaxCapacity")
        info.rawCurrentCapacity = props.int("AppleRawCurrentCapacity")
        info.nominalChargeCapacity = props.int("NominalChargeCapacity")

        // On Apple Silicon CurrentCapacity/MaxCapacity are percentages (MaxCapacity = 100),
        // on Intel both are mAh. The ratio is correct in both cases.
        if let current = props.int("CurrentCapacity"), let max = props.int("MaxCapacity"), max > 0 {
            info.stateOfCharge = Double(current) / Double(max) * 100
        }
        if let design = info.designCapacity, design > 0 {
            info.healthPercent = info.rawMaxCapacity.map { Double($0) / Double(design) * 100 }
            info.nominalHealthPercent = info.nominalChargeCapacity.map { Double($0) / Double(design) * 100 }
        }

        info.temperature = props.int("Temperature").map { Double($0) / 100 }
        info.virtualTemperature = props.int("VirtualTemperature").map { Double($0) / 100 }
        info.voltage = props.int("Voltage")
        info.amperage = props.int("Amperage")
        info.instantAmperage = props.int("InstantAmperage")
        if let v = info.voltage, let a = info.amperage {
            info.batteryPowerWatts = Double(v) * Double(a) / 1_000_000
        }
        info.isCharging = props.bool("IsCharging")
        info.externalConnected = props.bool("ExternalConnected")
        info.fullyCharged = props.bool("FullyCharged")

        func time(_ key: String) -> Int? {
            guard let value = props.int(key), value != unavailableTime, value >= 0 else { return nil }
            return value
        }
        info.timeToFull = time("AvgTimeToFull")
        info.timeToEmpty = time("AvgTimeToEmpty")
        info.timeRemaining = time("TimeRemaining")

        var cells = data.intArray("CellVoltage") ?? props.intArray("CellVoltage")
        // Older macOS publishes four slots whatever the pack (Mojave on a 2-cell MacBookAir6,2:
        // 4129, 4128, 0, 0): trailing zeros are unused slots when the other cells make up the pack voltage.
        if let all = cells, let last = all.lastIndex(where: { $0 != 0 }), last < all.count - 1,
           let pack = props.int("Voltage"), pack > 0 {
            let used = Array(all[...last])
            if abs(used.reduce(0, +) - pack) <= pack / 10 { cells = used }
        }
        if let cells, !cells.isEmpty {
            info.cellVoltages = cells
            if let lo = cells.min(), let hi = cells.max() {
                info.cellImbalance = hi - lo
            }
        }
        info.cellQmax = data.intArray("Qmax")
        info.cellResistance = data.intArray("WeightedRa")
        if let tables = data["RaTableRaw"] as? [Any], !tables.isEmpty { info.cellResistanceTables = tables.count }
        let life = data.dict("LifetimeData")
        if let life {
            info.lifetime = BatteryLifetime.parse(life)
        }
        // macOS 27 on M1 keeps TimeAtHighSoc beside LifetimeData (in the banks), not inside it.
        if info.lifetime != nil, info.lifetime?.timeAtHighSoc == nil,
           let block = (data["TimeAtHighSoc"] as? Data) ?? (props["TimeAtHighSoc"] as? Data) {
            info.lifetime?.timeAtHighSoc = block.map { String(format: "%02x", $0) }.joined()
        }
        info.cycleCountLastQmax = life?.int("CycleCountLastQmax") ?? data.int("CycleCountLastQmax")
        info.dailyMinSoc = data.int("DailyMinSoc") ?? props.int("DailyMinSoc")
        info.dailyMaxSoc = data.int("DailyMaxSoc") ?? props.int("DailyMaxSoc")
        let manufacturerData = (props["ManufacturerData"] as? Data) ?? (data["MfgData"] as? Data)
        info.identity = BatteryIdentity(
            chemistryID: data.int("ChemID"),
            manufacturerStrings: manufacturerData.map(BatteryIdentity.strings) ?? [],
            dataFlashWriteCount: data.int("DataFlashWriteCount"),
            manufactureDate: (data.int("ManufactureDate") ?? props.int("ManufactureDate")).flatMap(BatteryIdentity.manufactureDate)
        )
        if let ports = props["PortControllerInfo"] as? [[String: Any]] {
            info.powerDelivery = PowerDeliveryInfo.parse(ports)
        }
        if info.externalConnected == true, let details = props.dict("AdapterDetails"), details["UsbHvcMenu"] != nil {
            var pd = info.powerDelivery ?? PowerDeliveryInfo(sourceCapabilities: [], contract: nil, capabilityMismatch: nil,
                                                             attachCount: nil, detachCount: nil, hardResetCount: nil, portIndex: 0)
            pd.applyAdapterDetails(details)
            info.powerDelivery = pd
        }
        info.gaugeStateOfCharge = data.int("StateOfCharge")
        info.permanentFailureStatus = props.int("PermanentFailureStatus")
        info.cellDisconnectCount = props.int("BatteryCellDisconnectCount")

        if let details = props.dict("AdapterDetails"), details.count > 1 || details.int("FamilyCode") != 0 {
            var adapter = AdapterInfo()
            adapter.ratedWatts = details.int("Watts")
            adapter.voltage = details.int("AdapterVoltage")
            adapter.current = details.int("Current")
            adapter.name = details.string("Name")
            adapter.manufacturer = details.string("Manufacturer")
            adapter.model = details.string("Model")
            adapter.description = details.string("Description")
            adapter.familyCode = details.int("FamilyCode")
            adapter.isWireless = details.bool("IsWireless")
            adapter.firmwareVersion = details.string("FwVersion")
            adapter.hardwareVersion = details.string("HwVersion")
            adapter.serial = details.string("SerialString").map { includeSerial ? $0 : Privacy.mask($0) }
            info.adapter = adapter
        }

        if let telemetry = props.dict("PowerTelemetryData") {
            info.powerTelemetry = PowerTelemetry(
                systemPowerIn: telemetry.int("SystemPowerIn"),
                systemVoltageIn: telemetry.int("SystemVoltageIn"),
                systemCurrentIn: telemetry.int("SystemCurrentIn"),
                systemLoad: telemetry.int("SystemLoad"),
                batteryPower: telemetry.int("BatteryPower"),
                adapterEfficiencyLoss: telemetry.int("AdapterEfficiencyLoss")
            )
        }

        if let battery = info.batteryPowerWatts {
            let telemetry = info.powerTelemetry
            if let input = telemetry?.systemPowerIn, input > 0, info.externalConnected == true {
                let loss = Double(telemetry?.adapterEfficiencyLoss ?? 0) / 1000
                info.systemPowerWatts = Double(input) / 1000 - battery - loss
            } else if info.externalConnected != true {
                info.systemPowerWatts = -battery
            }
        }

        if let charger = props.dict("ChargerData") {
            info.charger = ChargerInfo(
                chargingCurrent: charger.int("ChargingCurrent"),
                chargingVoltage: charger.int("ChargingVoltage"),
                notChargingReason: charger.int("NotChargingReason"),
                slowChargingReason: charger.int("SlowChargingReason"),
                chargerInhibitReason: charger.int("ChargerInhibitReason"),
                timeChargingThermallyLimited: charger.int("TimeChargingThermallyLimited"),
                vacVoltageLimit: charger.int("VacVoltageLimit")
            )
        }

        let serial = props.string("Serial") ?? props.string("BatterySerialNumber") ?? data.string("Serial")
        info.serial = serial.map { includeSerial ? $0 : Privacy.mask($0) }
        return info
    }
}
