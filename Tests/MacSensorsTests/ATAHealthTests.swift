import CMacSensors
import Foundation
import Testing
@testable import MacSensors
import FixStatCore

@Suite struct ATAHealthTests {
    /// SMART data with the given attributes (id, current, worst, raw) and thresholds (id: value).
    static func smart(_ attributes: [(Int, Int, Int, UInt64)], thresholds: [Int: Int] = [:]) -> ([UInt8], [UInt8]) {
        var data = [UInt8](repeating: 0, count: 512)
        var limits = [UInt8](repeating: 0, count: 512)
        data[0] = 0x10
        for (entry, attribute) in attributes.enumerated() {
            let offset = 2 + entry * 12
            data[offset] = UInt8(attribute.0)
            data[offset + 3] = UInt8(attribute.1)
            data[offset + 4] = UInt8(attribute.2)
            for byte in 0..<6 { data[offset + 5 + byte] = UInt8((attribute.3 >> (8 * UInt64(byte))) & 0xFF) }
            if let limit = thresholds[attribute.0] {
                limits[offset] = UInt8(attribute.0)
                limits[offset + 1] = UInt8(limit)
            }
        }
        return (data, limits)
    }

    @Test func appleSanDiskCountersInMiB() throws {
        // APPLE SSD SD0128F (MacBookAir6,1): values as DriveDx and FixStat read them.
        let (data, limits) = Self.smart([(169, 100, 100, 863_462_491_872), (173, 176, 176, 2_319_331_033_727),
                                         (174, 100, 100, 67_315_794), (175, 100, 100, 50_407_295)],
                                        thresholds: [169: 10, 173: 100])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        #expect(health.bytesWritten == nil)
        health.model = "APPLE SSD SD0128F"
        #expect(health.bytesWritten == Double(50_407_295) * 1_048_576)
        #expect(health.bytesRead == Double(67_315_794) * 1_048_576)
        #expect(health.eraseCounts?.average == 639)
        #expect(health.eraseCounts?.maximum == 743)
        #expect(health.eraseCounts?.minimum == 540)
        // 169 stays at 100 on these drives; 173 (176 − its threshold 100) is the life left.
        #expect(health.lifeLeft?.attribute == 173)
        #expect(health.lifeLeft?.percent == 76)
    }

    @Test func parsesASamsungStyleSSD() throws {
        // Power-on hours with minutes packed above the low 32 bits, 241 in LBAs.
        let (data, limits) = Self.smart([(9, 95, 95, 0x0012_0000_1F40), (12, 99, 99, 1503), (177, 97, 97, 112),
                                         (194, 70, 55, 0x0028_0015_001E), (241, 99, 99, 20_000_000_000)],
                                        thresholds: [177: 0, 9: 0])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "Samsung SSD 860 EVO 500GB"
        #expect(health.powerOnHours == 8000)
        #expect(health.powerCycles == 1503)
        #expect(health.temperature == 30)
        #expect(health.attribute(241)?.raw == 20_000_000_000, "raw \(String(describing: health.attribute(241)))")
        #expect(health.bytesWritten == 10_240_000_000_000)
        #expect(health.lifeLeft?.percent == 97)
        #expect(health.lifeLeft?.attribute == 177)
        #expect(health.thresholdExceeded == false)
        #expect(health.failingAttributes.isEmpty)
    }

    @Test func noLifeWithoutAFamily() throws {
        // The same ids mean different things per vendor: without a known family no life is guessed,
        // whatever attribute looks like a percentage.
        let (data, limits) = Self.smart([(169, 100, 100, 191), (173, 88, 88, 900), (231, 92, 92, 0), (233, 99, 99, 0)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: -1))
        #expect(health.family == nil)
        #expect(health.lifeLeft == nil)
        health.model = "INTEL SSDSC2BW240A4"
        #expect(health.family == .intel)
        #expect(health.lifeLeft?.attribute == 233)
    }

    @Test func failingAttributeAndDriveVerdict() throws {
        let (data, limits) = Self.smart([(5, 9, 9, 2400), (197, 100, 100, 12)], thresholds: [5: 10])
        let health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 1))
        #expect(health.failingAttributes.map(\.id) == [5])
        #expect(health.reallocatedSectors == 2400)
        #expect(health.pendingSectors == 12)
        #expect(health.thresholdExceeded == true)
    }

    @Test func emptyTableIsNoData() {
        #expect(ATAHealth.parse(data: [UInt8](repeating: 0, count: 512), thresholds: [], exceeded: -1) == nil)
    }

    @Test func healthPercentOfBothKinds() {
        var nvme = SSDInfo()
        nvme.health = NVMeHealth(criticalWarning: 0, temperature: 30, availableSpare: 100, availableSpareThreshold: 10,
                                 percentageUsed: 3, bytesRead: 0, bytesWritten: 0, powerCycles: 0, powerOnHours: 0,
                                 unsafeShutdowns: 0, mediaErrors: 0, errorLogEntries: 0)
        #expect(nvme.healthPercent == 97)
        nvme.health?.percentageUsed = 130
        #expect(nvme.healthPercent == 0)
        var ata = SSDInfo()
        let (data, limits) = Self.smart([(177, 91, 91, 0)])
        ata.ata = ATAHealth.parse(data: data, thresholds: limits, exceeded: 0)
        ata.ata?.model = "Samsung SSD 850 EVO 1TB"
        #expect(ata.healthPercent == 91)
    }
}

@Suite struct DiskIOStatisticsTests {
    @Test func countersFromTheDriver() throws {
        let stats = try #require(DiskIOStatistics(["Operations (Read)": 4_540_273, "Bytes (Read)": 170_894_938_112,
                                                   "Errors (Read)": 2, "Retries (Read)": 5, "Errors (Write)": 0,
                                                   "Bytes (Write)": 92_284_043_264] as [String: Any]))
        #expect(stats.errors == 2)
        #expect(stats.retries == 5)
        #expect(stats.bytesWritten == 92_284_043_264)
        // A partition's statistics (no operation counts) are not the driver's.
        #expect(DiskIOStatistics(["Foo": 1] as [String: Any]) == nil)
    }

    @Test func smartStepsForTheTechnician() {
        let steps: [kern_return_t] = [0, 0, 0, kern_return_t(bitPattern: 0xe00002ca), kern_return_t(bitPattern: 0xe00002ca),
                                      kern_return_t(bitPattern: 0xe00002c7), FSATAStepNotRun]
        #expect(ATADrive.describe(steps: steps)
            == "plugin ok · interface ok · identify ok · read 0xe00002ca · retry 0xe00002ca · parent plugin 0xe00002c7")
    }
}

@Suite struct AppleAHCILifeTests {
    /// Values from DriveDx records of bench drives: life = 173 normalized − 100.
    @Test(arguments: [("APPLE SSD SM0128G", 145, 45), ("APPLE SSD SM0512G", 194, 94), ("APPLE SSD SM1024G", 193, 93),
                      ("APPLE SSD SD0256F", 166, 66)])
    func lifeFrom173(model: String, value: Int, expected: Int) throws {
        // 169 stays at 100 on SanDisk and reads 232–253 on Samsung: never the life.
        let (data, limits) = ATAHealthTests.smart([(9, 100, 100, 5054), (169, model.contains("SD") ? 100 : 253, 100, 1),
                                                   (173, value, value, 0x033A_0403_0397)],
                                                  thresholds: [169: 10, 173: 100])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = model
        #expect(health.lifeLeft?.percent == expected)
        #expect(health.lifeLeft?.attribute == 173)
        let erase = try #require(health.eraseCounts)
        #expect(erase.average == 919 && erase.maximum == 1027 && erase.minimum == 826)
    }

    @Test func otherDrivesKeepTheOrder() throws {
        // A non-Apple drive with 173 counting erases (threshold 0) still reads 177.
        let (data, limits) = ATAHealthTests.smart([(173, 150, 150, 900), (177, 91, 91, 108)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "Samsung SSD 860 EVO 250GB"
        #expect(health.lifeLeft?.attribute == 177)
        #expect(health.eraseCounts?.average == 108)
        // An unknown family gets no life figure at all (no guessing from attribute ids).
        health.model = "Unknown SSD"
        #expect(health.lifeLeft == nil)
    }
}

@Suite struct FamilyLifeTests {
    /// Kingston A400 (Phison, iMac18,3 bench): 231 raw 97 = life left, normalized 3 = used.
    @Test func phisonReadsTheRawValue() throws {
        let (data, limits) = ATAHealthTests.smart([(231, 3, 3, 97), (241, 100, 100, 11554), (244, 100, 100, 24),
                                                   (245, 100, 100, 108), (246, 100, 100, 2_167_904)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "KINGSTON SA400S37960G" // privacy:allow (model number)
        #expect(health.family == .phison)
        #expect(health.lifeLeft?.percent == 97)
        #expect(health.eraseCounts?.average == 24 && health.eraseCounts?.maximum == 108)
        #expect(health.bytesWritten == 11554.0 * 1_073_741_824)
    }

    /// WD Blue 3D (WDS500G2B0A bench): 230 raw byte 1 = 46 % used; 169 = bad blocks, not life. // privacy:allow (model number)
    @Test func westernDigitalReads230() throws {
        let (data, limits) = ATAHealthTests.smart([(166, 100, 100, 431), (168, 100, 100, 502), (169, 100, 100, 191),
                                                   (173, 100, 100, 461), (230, 100, 100, 0x2933_2E0A_2E0A),
                                                   (232, 100, 100, 100), (233, 100, 100, 233_377), (234, 100, 100, 251_649)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "WDC WDS500G2B0A-00SM50" // privacy:allow (model number)
        #expect(health.family == .westernDigital)
        #expect(health.lifeLeft?.percent == 54)
        #expect(health.lifeLeft?.attribute == 230)
        #expect(health.eraseCounts == ATAHealth.EraseCounts(average: 461, maximum: 502, minimum: 431))
    }
}

@Suite struct DataUnitTests {
    /// The Kingston UV400 under DATA (bench, 2026-11-07): 241 / 242 count GiB.
    @Test func kingstonCountsGiB() throws {
        let (data, limits) = ATAHealthTests.smart([(9, 100, 100, 1240), (174, 100, 100, 2382), (231, 46, 46, 54),
                                                   (241, 100, 100, 2601), (242, 100, 100, 8074)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        // Without the model the LBA reading (1.3 MB in 1 240 h) is implausible: unit unknown, no number.
        #expect(health.dataUnit == .unknown)
        #expect(health.bytesWritten == nil)
        #expect(SSDText.ataRows(health).contains { $0.1.contains("2.601") || $0.1.contains("2,601") || $0.1.contains("2601") })
        health.model = "KINGSTON SUV400S37240G"
        #expect(health.dataUnit == .gibibytes)
        #expect(health.bytesWritten == 2601.0 * 1_073_741_824)
        #expect(health.bytesRead == 8074.0 * 1_073_741_824)
        #expect(health.unsafeShutdowns == 2382, "174 when there is no 192")
        #expect(SSDText.attributeName(241, unit: health.dataUnit) != SSDText.attributeName(241))
    }

    @Test func siliconMotionCountsGiB() throws {
        // APS-SL3N-240 in a USB enclosure (bench, 2026-11-09): erase counts in 206 / 207 / 208.
        let (data, limits) = ATAHealthTests.smart([(9, 100, 100, 276), (206, 200, 200, 32), (207, 200, 200, 118),
                                                   (208, 200, 200, 85), (231, 91, 91, 9), (241, 100, 100, 6517),
                                                   (242, 100, 100, 3737)], thresholds: [231: 5])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "APS-SL3N -240"
        #expect(health.dataUnit == .gibibytes)
        #expect(health.bytesWritten == 6517.0 * 1_073_741_824)
        #expect(health.lifeLeft?.percent == 91)
        #expect(health.lifeLeft?.attribute == 231)
    }

    @Test func lbasStayLBAs() throws {
        // Samsung 870 EVO: LBAs, plausible for 1 636 h.
        let (data, limits) = ATAHealthTests.smart([(9, 99, 99, 1636), (241, 99, 99, 3_814_602_913)])
        var health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        health.model = "Samsung SSD 870 EVO 500G"
        #expect(health.dataUnit == .lba)
        #expect(health.bytesWritten == 3_814_602_913.0 * 512)
        // A new drive with little written and few hours is not "unknown".
        let (fresh, freshLimits) = ATAHealthTests.smart([(9, 100, 100, 12), (241, 100, 100, 2_000_000)])
        #expect(try #require(ATAHealth.parse(data: fresh, thresholds: freshLimits, exceeded: 0)).dataUnit == .lba)
    }
}

@Suite struct ExternalDriveTests {
    @Test func samsungSATAReportsOnlyAirflowTemperature() throws {
        // Samsung 870 EVO behind an ASMedia USB bridge: no 194, 190 raw = 28 °C.
        let (data, limits) = ATAHealthTests.smart([(9, 99, 99, 1636), (177, 99, 99, 5), (190, 72, 44, 0x2C_1E1C)])
        let health = try #require(ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        #expect(health.temperature == 28)
    }

    @Test func usbDriveTexts() throws {
        let (data, limits) = ATAHealthTests.smart([(177, 99, 99, 5), (199, 99, 99, 1)])
        var drive = ATADrive(model: "Samsung SSD 870 EVO 500G", firmware: "0", serial: nil, medium: "Solid State",
                             interconnect: "USB", capacity: 500_107_862_016,
                             health: ATAHealth.parse(data: data, thresholds: limits, exceeded: 0))
        drive.usb = USBDeviceInfo(name: "Storage Device", vendorID: 0x174C, productID: 0x1153, speed: 3, portNumber: nil)
        drive.bsdName = "disk4"
        drive.smartCapable = true
        let identity = SSDText.externalIdentity(drive)
        #expect(identity.contains("ASMedia, 174c:1153"), "\(identity)")
        #expect(!identity.contains("FW 0"), "the bridge's placeholder firmware is hidden: \(identity)")
        // CRC errors of a drive in an enclosure point at the enclosure, not at a SATA cable.
        let findings = SSDText.externalFindings(drive)
        #expect(findings.count == 1)
        #expect(findings.first?.contains("USB") == true, "\(findings)")
        #expect(SSDText.externalSMARTProblem(drive) == nil)

        drive.health = nil
        drive.smartCapable = false
        #expect(SSDText.externalSMARTProblem(drive)?.contains("USB") == true)
        #expect(!SSDText.needsFullDiskAccess(drive))
        // Big Sur passes no SMART through the same adapter: the text names macOS too.
        #expect(SSDText.externalSMARTProblem(drive, macOSMajor: 11)?.contains("macOS 11") == true)
        #expect(SSDText.externalSMARTProblem(drive, macOSMajor: 26)?.contains("macOS 11") == false)
        #expect(SSDText.externalSMARTProblem(drive, macOSMajor: 15)?.contains("macOS 26") == true)
    }

    @Test func thunderboltNVMeTexts() {
        var drive = ATADrive(model: "Samsung SSD 970 EVO Plus 2TB", firmware: "2B2QEXM7", serial: nil, medium: "Solid State",
                             interconnect: "PCI-Express", capacity: 2_000_398_934_016)
        drive.nvme = true
        drive.thunderbolt = true
        drive.smartCapable = true
        // NVMe SMART capable but the read failed: say so, no Full Disk Access hint (that is ATA only).
        #expect(SSDText.externalSMARTProblem(drive)?.contains("SMART") == true)
        #expect(!SSDText.needsFullDiskAccess(drive))
        drive.nvmeHealth = NVMeHealth(criticalWarning: 0, temperature: 47, availableSpare: 100, availableSpareThreshold: 10,
                                      percentageUsed: 84, bytesRead: 1e12, bytesWritten: 2e12, powerCycles: 10,
                                      powerOnHours: 100, unsafeShutdowns: 1, mediaErrors: 0, errorLogEntries: 0)
        #expect(SSDText.externalSMARTProblem(drive) == nil)
        #expect(SSDText.externalIdentity(drive).contains("Thunderbolt"))
        #expect(SSDText.externalHealthSummary(drive)?.contains("84") == true)
        #expect(SSDText.externalHealthRows(drive).count == SSDText.healthRows(drive.nvmeHealth!).count)
        #expect(SSDText.externalAttributes(drive) == nil)
        #expect(SSDText.externalFindings(drive).count == 1, "most of the rated endurance used")
    }
}

/// Wear estimate, power loss share and TRIM (bench drives, 2026-11-09).
@Suite struct SSDWearTextTests {
    @Test func enduranceNeedsEnoughWear() {
        // WD Blue 500 GB: 46 % used after 68,782 GiB.
        let written = 68_782.0 * 1_073_741_824
        let left = SSDText.remainingEndurance(usedPercent: 46, written: written)
        #expect(left.map { abs($0 / written - 54.0 / 46.0) < 0.001 } == true)
        // 3 % (this Mac's Apple NVMe): too coarse to project.
        #expect(SSDText.remainingEndurance(usedPercent: 3, written: written) == nil)
        #expect(SSDText.remainingEndurance(usedPercent: 100, written: written) == nil)
    }

    @Test func powerLossShare() {
        #expect(SSDText.unsafeShutdownFinding(432, of: 529) != nil)     // Apacer, 82 %
        #expect(SSDText.unsafeShutdownFinding(2_382, of: 4_834) != nil) // Kingston in a USB box, 49 %
        #expect(SSDText.unsafeShutdownFinding(103, of: 722) == nil)     // Apple NVMe, 14 %
        #expect(SSDText.unsafeShutdownFinding(820, of: 3_473) == nil)   // WD Blue, 24 %
        #expect(SSDText.unsafeShutdownFinding(10, of: 12) == nil)       // too few to say
    }

    @Test func trimOffIsAFinding() {
        var h = ATAHealth(attributes: [], thresholdExceeded: false, model: "KINGSTON SA400S37960G") // privacy:allow (model number)
        h.trimEnabled = false
        #expect(SSDText.ataFindings(h).contains(SSDText.trimOff))
        #expect(SSDText.ataRows(h).contains { $0.0 == "TRIM" })
        h.trimEnabled = nil
        #expect(!SSDText.ataFindings(h).contains(SSDText.trimOff))
    }

    /// A Toshiba MK5065GSXF laptop hard disk in a USB enclosure (bench, 2026-12): 1.2 million head // privacy:allow (model number)
    /// load / unload cycles, which the drive itself rates 1 / 100.
    @Test func hardDiskMechanicalWear() {
        func a(_ id: Int, _ current: Int, _ raw: UInt64) -> ATASMARTAttribute {
            ATASMARTAttribute(id: id, current: current, worst: current, threshold: 0, raw: raw)
        }
        var h = ATAHealth(attributes: [a(4, 100, 2_186), a(5, 100, 0), a(9, 49, 20_654), a(10, 143, 0), a(12, 100, 897),
                                       a(191, 100, 60), a(192, 100, 253), a(193, 1, 1_245_120), a(197, 100, 0)],
                          thresholdExceeded: false, model: "TOSHIBA MK5065GSXF") // privacy:allow (model number)
        // Read as an SSD it shows none of this.
        #expect(!SSDText.ataRows(h).contains { $0.0 == "Head load / unload cycles" })
        h.rotational = true
        let rows = SSDText.ataRows(h)
        #expect(rows.contains { $0.0 == "Head load / unload cycles" })
        #expect(rows.contains { $0.0 == "Emergency head retracts" })
        #expect(!rows.contains { $0.0 == "Unsafe shutdowns" })
        let findings = SSDText.ataFindings(h)
        #expect(findings.count == 1)
        #expect(findings.first?.contains("1 / 100") == true)
        #expect(SSDText.attributeName(193, hardDisk: true) == "Head load / unload cycles")
        #expect(SSDText.healthGood(hardDisk: true) == "Disk health is good.")
        // Headline: the lowest of the drive's own values (193 at 1, power-on hours at 49).
        #expect(h.hardDiskRating?.value == 1)
        #expect(h.hardDiskRating?.attribute == 193)
        #expect(SSDText.hardDiskSummary(h) == "Health 1 / 100 (the drive's own value: head load / unload cycles)")
        // A spin-up retry is a finding too.
        h.attributes.append(a(10, 100, 3))
        h.attributes.removeAll { $0.id == 10 && $0.raw == 0 }
        #expect(SSDText.ataFindings(h).count == 2)
    }

    /// Values that start at 200 count as 100 % there (a current or worst value above 100 shows it;
    /// Western Digital's 193 always starts at 200).
    @Test func hardDiskRatingScale() {
        func a(_ id: Int, _ current: Int, _ worst: Int) -> ATASMARTAttribute {
            ATASMARTAttribute(id: id, current: current, worst: worst, threshold: 0, raw: 0)
        }
        var h = ATAHealth(attributes: [a(193, 150, 150), a(9, 90, 90)], thresholdExceeded: false, model: "WDC WD5000LPVX") // privacy:allow (model number)
        h.rotational = true
        #expect(h.hardDiskRating?.value == 75)
        #expect(h.hardDiskRating?.attribute == 193)
        var other = ATAHealth(attributes: [a(5, 200, 200), a(9, 97, 97)], thresholdExceeded: false, model: "ST500LM012") // privacy:allow (model number)
        other.rotational = true
        #expect(other.hardDiskRating?.value == 97)
        other.rotational = false
        #expect(other.hardDiskRating == nil)
    }
}
