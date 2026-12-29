import Foundation

/// Reference values of known-genuine parts (`SensorMaps/parts.json`).
public struct PartsReference: Codable, Sendable, Equatable {
    public struct Battery: Codable, Sendable, Equatable {
        public var designCapacity: [Int]
        public var chemistryIDs: [Int]
        public var gauges: [String]
        public var cellCount: Int?
        public var cellVendors: [String]
        public var samples: Int?
    }

    public struct Adapter: Codable, Sendable, Equatable {
        public var id: String
        public var name: String
        public var manufacturer: String?
        public var watts: Int?
        /// [mV, mA] pairs.
        public var profiles: [[Int]]?
        public var firmware: [String]?
        public var samples: Int?
    }

    public var schemaVersion: Int
    /// Free-text note at the top of parts.json (kept when the file is rewritten).
    public var note: String?
    public var batteries: [String: Battery]
    public var adapters: [Adapter]

    public init(batteries: [String: Battery] = [:], adapters: [Adapter] = []) {
        schemaVersion = 1
        self.batteries = batteries
        self.adapters = adapters
    }

    public static func load(from url: URL) throws -> PartsReference {
        try JSONDecoder().decode(PartsReference.self, from: Data(contentsOf: url))
    }
}

/// Health as reported by macOS (System Information).
public struct MacOSBatteryHealth: Codable, Sendable, Equatable {
    /// e.g. "Good", "Check Battery", "Service Recommended".
    public var condition: String?
    /// e.g. "78%".
    public var maximumCapacity: String?

    public init(condition: String?, maximumCapacity: String?) {
        self.condition = condition
        self.maximumCapacity = maximumCapacity
    }

    /// Runs `system_profiler SPPowerDataType -json` (about a second).
    public static func read() -> MacOSBatteryHealth? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPPowerDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return parse(data)
    }

    static func parse(_ data: Data) -> MacOSBatteryHealth? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPPowerDataType"] as? [[String: Any]],
              let battery = items.first(where: { ($0["_name"] as? String) == "spbattery_information" }),
              let health = battery["sppower_battery_health_info"] as? [String: Any] else { return nil }
        return MacOSBatteryHealth(condition: health["sppower_battery_health"] as? String,
                                  maximumCapacity: health["sppower_battery_health_maximum_capacity"] as? String)
    }

    /// The maximum capacity as a number: system_profiler formats it in the system language
    /// ("77%", "%77" in Turkish), so it is shown through FixStat's own formatting.
    public var maximumCapacityPercent: Int? {
        guard let text = maximumCapacity else { return nil }
        let digits = text.filter { $0.isASCII && $0.isNumber }
        return digits.isEmpty ? nil : Int(digits)
    }

    /// True for "Good" / "Normal".
    public var isGood: Bool {
        guard let condition else { return false }
        return ["good", "normal"].contains(condition.lowercased())
    }
}

/// Evidence-based originality check for the battery and the power adapter.
///
/// macOS offers no "genuine part" flag for Mac batteries, and a clone can copy
/// every digital field; the result is therefore "consistent with genuine",
/// "suspicious" or "not enough reference data", with the evidence listed.
public struct PartCheck: Codable, Sendable, Equatable {
    public enum Verdict: String, Codable, Sendable {
        case consistent, suspicious, unknown
    }

    public enum Status: String, Codable, Sendable {
        case pass, warn, info
    }

    public struct Item: Codable, Sendable, Equatable {
        /// Stable id, used as localization key by the app.
        public let id: String
        public let status: Status
        /// Values involved (not localized), e.g. "bq20z451" or "4382 / 4382".
        public let detail: String
    }

    public let verdict: Verdict
    public let items: [Item]

    static func verdict(for items: [Item]) -> Verdict {
        if items.contains(where: { $0.status == .warn }) { return .suspicious }
        // Reference-based evidence (not just "data present") is needed for a positive verdict.
        let referencePasses = items.filter { $0.status == .pass && $0.id.hasPrefix("ref.") }.count
        return referencePasses >= 2 ? .consistent : .unknown
    }

    // MARK: Battery

    /// Highest cell Qmax a genuine pack reports, as a share of its design capacity (new packs
    /// stay within a few percent of it).
    static let qmaxDesignLimit = 1.25
    /// Genuine samples of a model before an unknown chemistry ID makes a pack suspicious.
    static let chemistryMinimumSamples = 5

    /// Lifetime records that clone gauges ship with. A genuine gauge keeps counting (operating hours,
    /// average temperature, time at a high charge), so its record differs from pack to pack; these
    /// came from aftermarket packs of four different Intel MacBook Pros (13,1, 14,1, 14,2, 14,3) whose
    /// whole lifetime block, the 64-byte `Raw` data included, was identical.
    struct CloneLifetime {
        let operatingTime: Int
        let averageTemperature: Double
        let timeAtHighSoc: String
    }

    static let cloneLifetimes = [
        CloneLifetime(operatingTime: 28160, averageTemperature: 27.3, timeAtHighSoc: "00000000230500001200000000000000"),
    ]

    static func isCloneLifetime(_ life: BatteryLifetime) -> Bool {
        cloneLifetimes.contains { clone in
            life.totalOperatingTime == clone.operatingTime && life.timeAtHighSoc == clone.timeAtHighSoc
                && life.averageTemperature.map { abs($0 - clone.averageTemperature) < 0.05 } == true
        }
    }

    /// Temperature samples per operating hour of a genuine Apple Silicon gauge (16.000 on every bench
    /// pack, M1 to M5).
    static let temperatureSamplesPerHour = 16.0
    /// Margin for a pack assembled before the model was introduced, and for a model introduced late in
    /// the year its name gives.
    static let packAgeMarginYears = 1.0

    /// `modelYear`: the year of the Mac's marketing name (`SystemInfo.modelYear`).
    /// `macOSMajor`: macOS before 11 (Mojave on a MacBookAir6,2) does not publish the gauge's Qmax list,
    /// lifetime record or chemistry, whatever the pack.
    public static func battery(_ b: BatteryInfo, model: String, modelYear: Int? = nil, reference: PartsReference,
                               now: Date = Date(),
                               macOSMajor: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> PartCheck {
        var items: [Item] = []
        let ref = reference.batteries[model]
        let gauge = b.gaugeDeviceName ?? ""

        if let ref {
            // An empty list means no reference value was recorded: no check.
            if !ref.gauges.isEmpty {
                items.append(Item(id: "ref.gauge", status: ref.gauges.contains(gauge) ? .pass : .warn, detail: gauge))
            }
            if let chem = b.identity?.chemistryID, !ref.chemistryIDs.isEmpty {
                // The chemistry follows the cell maker, and genuine packs of one model come from
                // several makers (Mac14,2: COS 21620 and ATL 21353): an ID not seen yet only
                // counts against the pack once the model has enough genuine samples.
                let unseen: Status = (ref.samples ?? 0) >= chemistryMinimumSamples ? .warn : .info
                items.append(Item(id: "ref.chemistry", status: ref.chemistryIDs.contains(chem) ? .pass : unseen,
                                  detail: String(chem)))
            }
            if let design = b.designCapacity, !ref.designCapacity.isEmpty {
                let ok = ref.designCapacity.contains { abs($0 - design) <= max(1, $0 / 100) }
                items.append(Item(id: "ref.designCapacity", status: ok ? .pass : .warn,
                                  detail: "\(design) / \(ref.designCapacity.map(String.init).joined(separator: ", ")) mAh"))
            }
            if let cells = b.cellVoltages?.count, let expected = ref.cellCount {
                items.append(Item(id: "ref.cellCount", status: cells == expected ? .pass : .warn, detail: "\(cells) / \(expected)"))
            }
            if let vendor = b.identity?.manufacturerStrings.last {
                items.append(Item(id: "ref.cellVendor", status: ref.cellVendors.contains(vendor) ? .pass : .info, detail: vendor))
            }
        } else {
            items.append(Item(id: "noReference", status: .info, detail: model))
            items.append(Item(id: "gauge", status: gauge.lowercased().hasPrefix("bq") ? .info : .warn, detail: gauge))
        }

        let strings = b.identity?.manufacturerStrings ?? []
        items.append(Item(id: "manufacturerData", status: strings.isEmpty ? .warn : .pass,
                          detail: strings.joined(separator: " · ")))
        // A genuine gauge always publishes Qmax, resistance and lifetime data; a pack that hides them
        // is suspicious. When the design capacity, chemistry and cells are missing too, this macOS
        // keeps the gauge data somewhere FixStat does not read: no evidence either way. The detail
        // lists what is missing ("qmax,resistance,lifetime"; PartText names them).
        let hasResistance = (b.cellResistance?.isEmpty == false) || (b.cellResistanceTables ?? 0) > 0
        var missing: [String] = []
        if b.cellQmax?.isEmpty != false { missing.append("qmax") }
        if !hasResistance { missing.append("resistance") }
        if b.lifetime == nil { missing.append("lifetime") }
        let unreadable = b.designCapacity == nil && b.identity?.chemistryID == nil && b.cellVoltages == nil
        if missing.isEmpty {
            items.append(Item(id: "gaugeData", status: .pass, detail: ""))
        } else if unreadable {
            items.append(Item(id: "gaugeData", status: .info, detail: ""))
        } else if macOSMajor < 11 {
            // This macOS keeps the data to itself: no evidence either way.
            items.append(Item(id: "gaugeData", status: .info, detail: missing.joined(separator: ",")))
        } else if missing == ["resistance"] {
            // Only the resistance table: some macOS versions leave it out for genuine packs (Big Sur on a
            // MacBookPro13,2 with a genuine pack), but a clone gauge may not keep one either.
            items.append(Item(id: "gaugeData.resistance", status: .info, detail: "resistance"))
        } else {
            items.append(Item(id: "gaugeData", status: .warn, detail: missing.joined(separator: ",")))
        }
        // Series cells cannot hold far more than the pack's design capacity: a clone gauge that
        // reports such Qmax values (e.g. 7150 mAh on a 4270 mAh pack) made them up.
        if let design = b.designCapacity, design > 0, let highest = b.cellQmax?.max(), highest > 0 {
            let plausible = Double(highest) <= Double(design) * qmaxDesignLimit
            items.append(Item(id: "qmax", status: plausible ? .pass : .warn, detail: "\(highest) / \(design) mAh"))
        }
        let serialLength = b.serial?.count ?? 0
        items.append(Item(id: "serial", status: serialLength >= 10 ? .pass : .warn, detail: ""))
        if let cycles = b.cycleCount, let hours = b.lifetime?.totalOperatingTime, cycles < 5, hours > 500 {
            items.append(Item(id: "cycleReset", status: .warn, detail: "\(cycles) / \(hours) h"))
        }
        // A pack older than the Mac model is a used pack or carries a made-up record: its manufacture
        // date, or else the gauge's operating time (which can only be shorter than the pack's age).
        let year = 365.25 * 86400
        let madeYears = b.identity?.manufactureDate.map { now.timeIntervalSince($0) / year }
        if let age = madeYears ?? b.lifetime?.operatingYears, let modelYear,
           let introduced = Calendar(identifier: .gregorian).date(from: DateComponents(year: modelYear, month: 1, day: 1)) {
            let modelAge = now.timeIntervalSince(introduced) / year
            if age > modelAge + packAgeMarginYears {
                items.append(Item(id: "packAge", status: .warn,
                                  detail: String(format: "%.1f / %.1f", age, max(0, modelAge))))
            }
        }
        // The gauge cannot have counted longer than the pack exists (a month of margin: one bench gauge
        // started four days before its date).
        if let made = madeYears, let operating = b.lifetime?.operatingYears, operating > made + 30.0 / 365.25 {
            items.append(Item(id: "gaugeClock", status: .warn, detail: String(format: "%.1f / %.1f", operating, made)))
        }
        // Genuine gauges sample the temperature 16 times an hour, and both counters run from the same
        // clock: a record that breaks the ratio was not kept by such a gauge.
        if let samples = b.lifetime?.temperatureSamples, let hours = b.lifetime?.totalOperatingTime, hours >= 100 {
            let ratio = Double(samples) / Double(hours)
            let consistent = abs(ratio - temperatureSamplesPerHour) <= 0.2
            items.append(Item(id: "gaugeCounters", status: consistent ? .pass : .warn,
                              detail: String(format: "%.2f / h", ratio)))
        }
        if let life = b.lifetime, isCloneLifetime(life) {
            items.append(Item(id: "cloneLifetime", status: .warn, detail: life.totalOperatingTime.map { "\($0) h" } ?? ""))
        }
        return PartCheck(verdict: verdict(for: items), items: items)
    }

    // MARK: Adapter

    /// nil when no adapter details are available (not connected / not reported).
    public static func adapter(_ b: BatteryInfo, reference: PartsReference) -> PartCheck? {
        guard b.externalConnected == true, let adapter = b.adapter, adapter.name != nil || adapter.manufacturer != nil else {
            return nil
        }
        var items: [Item] = []
        let manufacturer = adapter.manufacturer ?? ""
        items.append(Item(id: "adapter.manufacturer", status: manufacturer == "Apple Inc." ? .pass : .warn, detail: manufacturer))

        // Some adapters report their name with a trailing space ("70W USB-C Power Adapter ").
        let name = (adapter.name ?? "").trimmingCharacters(in: .whitespaces)
        if let nameWatts = Int(name.prefix { $0.isNumber }), let watts = adapter.ratedWatts {
            let ok = watts <= nameWatts && watts >= nameWatts - 6
            items.append(Item(id: "adapter.nameWatts", status: ok ? .pass : .warn, detail: "\(name) · \(watts) W"))
        }
        items.append(Item(id: "adapter.serial", status: (adapter.serial?.count ?? 0) >= 8 ? .pass : .warn, detail: ""))

        let id = adapter.model ?? ""
        if let ref = reference.adapters.first(where: { $0.id.lowercased() == id.lowercased() }) {
            items.append(Item(id: "ref.adapter.id", status: ref.name == name ? .pass : .warn, detail: "\(id) · \(ref.name)"))
            if let firmware = ref.firmware, let current = adapter.firmwareVersion {
                items.append(Item(id: "ref.adapter.firmware", status: firmware.contains(current) ? .pass : .info, detail: current))
            }
            if let profiles = ref.profiles, let offered = b.powerDelivery?.offeredProfiles, !offered.isEmpty {
                let actual = offered.map { [$0.maxVoltage ?? 0, $0.maxCurrent ?? 0] }
                items.append(Item(id: "ref.adapter.profiles", status: actual == profiles ? .pass : .warn,
                                  detail: actual.map { "\($0[0] / 1000)V \(Double($0[1]) / 1000)A" }.joined(separator: ", ")))
            }
        } else {
            items.append(Item(id: "adapter.noReference", status: .info, detail: id.isEmpty ? name : "\(id) · \(name)"))
        }
        return PartCheck(verdict: verdict(for: items), items: items)
    }
}
