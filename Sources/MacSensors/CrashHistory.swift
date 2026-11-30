import Foundation

/// A kernel panic report from DiagnosticReports.
public struct PanicReport: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(date.timeIntervalSince1970)-\(summary.hashValue)" }
    public let date: Date
    /// First line of the panic string, e.g. "panic(cpu 4 caller 0x…): SMC PANIC - …".
    public let summary: String
    /// Full panic string as written by the kernel.
    public let panicString: String
    /// "Panicked task …: pid N: name" if present.
    public let panickedProcess: String?
    /// Best guess of the affected area (see `PanicReport.areas`).
    public let area: String?
    /// Kept by the T2 chip (`ProxiedDevice-Bridge`): either a macOS panic it recorded or a panic of its own
    /// (area "t2"). Intel T2 Macs may keep a macOS panic only there.
    public var recordedByT2 = false

    /// Keyword → area, checked in order. Hints only; the panic string is authoritative.
    public static let areas: [(keyword: String, area: String)] = [
        ("SMC PANIC", "smc"), ("AppleSMC", "smc"),
        ("AOP PANIC", "aop"), ("AOP", "aop"),
        ("thermalmonitord", "thermal"),
        ("Sleep transition timed out", "sleepwake"), ("sleep wake", "sleepwake"),
        ("watchdog timeout", "watchdog"), ("WDT", "watchdog"),
        ("ANS2", "ssd"), ("AppleANS", "ssd"), ("NVMe", "ssd"),
        ("DCP", "display"), ("AppleDisplay", "display"),
        ("AGX", "gpu"), ("GPU", "gpu"),
        ("i2c", "i2c"), ("I2C", "i2c"),
        ("PMU", "power"), ("AppleSPMI", "power"),
        ("USB", "usb"), ("AppleT8103TypeC", "usb"), ("HPM", "usb"),
        ("Bluetooth", "wireless"), ("AppleBCMWLAN", "wireless"),
    ]

    public static func area(for text: String) -> String? {
        areas.first { text.contains($0.keyword) }?.area
    }

    /// Parses a `.panic` / `.ips` file: a one-line JSON header followed by a JSON
    /// body with `panicString` (Apple Silicon) or `macOSPanicString`.
    public static func parse(_ text: String, fileDate: Date) -> PanicReport? {
        let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first else { return nil }
        let header = (try? JSONSerialization.jsonObject(with: Data(first.utf8))) as? [String: Any]
        let bugType = header?["bug_type"] as? String
        guard bugType == nil || bugType == "210" || bugType == "288" else { return nil }
        var body: [String: Any] = [:]
        if parts.count > 1, let object = try? JSONSerialization.jsonObject(with: Data(parts[1].utf8)) as? [String: Any] {
            body = object
        }
        // The T2 chip keeps its own report of a macOS panic: its `panicString` only says "macOS panic
        // detected", the macOS panic is in `macOSPanicString`.
        let bridge = (header?["os_version"] as? String)?.hasPrefix("Bridge OS") == true
            || (body["product"] as? String)?.hasPrefix("iBridge") == true
        let causedByMacOS = (header?["caused_by"] as? String) == "macos"
            || (body["panicString"] as? String)?.contains("macOS panic detected") == true
        let candidates = bridge && causedByMacOS ? [body["macOSPanicString"], body["panicString"]]
                                                 : [body["panicString"], body["macOSPanicString"]]
        guard let panic = candidates.compactMap({ $0 as? String }).first(where: { !$0.isEmpty }) else { return nil }

        var date = fileDate
        if let stamp = (header?["timestamp"] ?? body["date"]) as? String {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            for format in ["yyyy-MM-dd HH:mm:ss.SS Z", "yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ss.SSSSSS Z"] {
                formatter.dateFormat = format
                if let parsed = formatter.date(from: stamp) { date = parsed; break }
            }
        }
        let lines = panic.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
        let summary = lines.first { !$0.isEmpty } ?? panic
        let process = lines.first { $0.hasPrefix("Panicked task") }
            .map { line -> String in
                // "Panicked task 0x…: pid 0: kernel_task" (Apple Silicon), "…: 5 threads: pid 694: name" (Intel).
                if let pid = line.range(of: "pid ") { return String(line[pid.lowerBound...]) }
                return line.components(separatedBy: ": ").dropFirst().joined(separator: ": ")
            }
        let ownArea = bridge && !causedByMacOS ? "t2" : nil
        // Intel panics end with every loaded kext (IONVMeFamily, AGPUWrangler, …): not a hint of the area.
        let judged = panic.components(separatedBy: "loaded kexts:").first ?? panic
        var report = PanicReport(date: date, summary: summary, panicString: panic, panickedProcess: process,
                                 area: ownArea ?? area(for: summary) ?? area(for: judged))
        report.recordedByT2 = bridge
        return report
    }

    /// Bits that a value in this panic has flipped (see `flippedBits(in:)`).
    public var flippedBits: [Int] { Self.flippedBits(in: panicString) }

    /// Values in a panic string that are one bit away from what they must be, a typical trace of a memory
    /// fault (RAM, its supply or the memory controller) rather than of a software bug:
    /// - a freed zone element "modified after free" by a value with a single bit set;
    /// - on Intel, a register of a kernel trap holding an address one bit away from a valid kernel address
    ///   (0xff7fff95… instead of 0xffffff95…: a non-canonical address no code creates on purpose).
    /// Arm64 register dumps are not judged: signed pointers carry arbitrary upper bits.
    public static func flippedBits(in text: String) -> [Int] {
        var bits = Set<Int>()
        let freed = try! NSRegularExpression(pattern: "modified after free \\(off:\\s*\\d+, val:\\s*0x([0-9a-fA-F]{1,16})")
        for match in freed.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range(at: 1), in: text), let value = UInt64(text[range], radix: 16),
                  value.nonzeroBitCount == 1 else { continue }
            bits.insert(value.trailingZeroBitCount)
        }
        if text.contains("Kernel trap at"), text.contains("RAX:") {
            // Only the register dump, not the backtrace or the zone map.
            let dump = text.components(separatedBy: "Backtrace").first ?? text
            let registers = try! NSRegularExpression(pattern: "\\b(?:R[A-Z0-9]{1,2}|CR2):\\s*0x([0-9a-fA-F]{16})\\b")
            for match in registers.matches(in: dump, range: NSRange(dump.startIndex..., in: dump)) {
                guard let range = Range(match.range(at: 1), in: dump), let value = UInt64(dump[range], radix: 16),
                      let bit = bitAwayFromKernelAddress(value) else { continue }
                bits.insert(bit)
            }
        }
        return bits.sorted()
    }

    /// The bit to flip to turn `value` into a canonical x86-64 kernel address (bits 47 – 63 all set), when
    /// exactly one bit stands in the way and the value otherwise looks like one (bits 40 – 46 set).
    static func bitAwayFromKernelAddress(_ value: UInt64) -> Int? {
        let top = value >> 48
        let bit47 = (value >> 47) & 1
        let middle = (value >> 40) & 0x7f
        guard middle == 0x7f else { return nil }
        if bit47 == 1, top != 0xffff, (~top & 0xffff).nonzeroBitCount == 1 {
            return 48 + (~top & 0xffff).trailingZeroBitCount
        }
        if bit47 == 0, top == 0xffff { return 47 }
        return nil
    }
}

/// A "Previous shutdown cause" entry from the unified log.
public struct ShutdownEvent: Codable, Sendable, Equatable, Identifiable {
    public var id: Double { date.timeIntervalSince1970 }
    public let date: Date
    public let code: Int

    /// Meaning of common codes as documented by the repair community. Not
    /// official; exact meanings can differ between models.
    public static let meanings: [Int: String] = [
        5: "normal", 3: "hardShutdown", 0: "powerLoss", -3: "overTemperature",
        -60: "batteryEmpty", -61: "smcWatchdog", -62: "watchdog", -71: "memoryTemperature",
        -74: "batteryTemperature", -75: "adapterCommunication", -78: "adapterCurrent",
        -79: "batteryCurrent", -86: "proximityTemperature", -95: "cpuTemperature",
        -100: "powerSupplyTemperature", -103: "batteryCellVoltage", -104: "battery",
        -127: "pmuForced", -128: "unknownCritical",
    ]

    public var meaning: String? { Self.meanings[code] }
    /// 5 (normal) and 3 (power button held) are not faults.
    public var isFault: Bool { code != 5 && code != 3 }

    /// Parses `log show --style ndjson` output.
    public static func parse(ndjson: String) -> [ShutdownEvent] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSZ"
        let regex = try! NSRegularExpression(pattern: "Previous shutdown cause:\\s*(-?\\d+)")
        return ndjson.split(separator: "\n").compactMap { line -> ShutdownEvent? in
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let message = object["eventMessage"] as? String,
                  let match = regex.firstMatch(in: message, range: NSRange(message.startIndex..., in: message)),
                  let range = Range(match.range(at: 1), in: message),
                  let code = Int(message[range]) else { return nil }
            let stamp = object["timestamp"] as? String ?? ""
            return ShutdownEvent(date: formatter.date(from: stamp) ?? Date.distantPast, code: code)
        }
    }
}

public enum CrashHistory {
    /// `-FixStatPanicDirectory PATH` adds a folder (e.g. panic reports copied from another Mac) for checking the panel.
    public static var reportDirectories: [URL] {
        let extra = UserDefaults.standard.string(forKey: "FixStatPanicDirectory").map { [URL(fileURLWithPath: $0)] } ?? []
        return systemReportDirectories + extra
    }

    static let systemReportDirectories = [
        URL(fileURLWithPath: "/Library/Logs/DiagnosticReports"),
        URL(fileURLWithPath: "/Library/Logs/DiagnosticReports/Retired"),
        // Panics the T2 chip recorded (Intel Macs with T2), macOS panics included.
        URL(fileURLWithPath: "/Library/Logs/DiagnosticReports/ProxiedDevice-Bridge"),
        URL(fileURLWithPath: "/Library/Logs/DiagnosticReports/ProxiedDevice-Bridge/Retired"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports"),
    ]

    /// All readable panic reports, newest first. File names (which contain the
    /// computer name) are not kept.
    public static func panics(in directories: [URL] = reportDirectories) -> [PanicReport] {
        var reports: [PanicReport] = []
        for directory in directories {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { continue }
            for name in names where name.hasSuffix(".panic") || (name.hasSuffix(".ips") && name.lowercased().contains("panic"))
                || (name.hasPrefix("Kernel") && name.hasSuffix(".ips")) {
                let url = directory.appendingPathComponent(name)
                guard let data = FileManager.default.contents(atPath: url.path),
                      let text = String(data: data, encoding: .utf8) else { continue }
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
                if let report = PanicReport.parse(text, fileDate: modified) { reports.append(report) }
            }
        }
        // The same panic can be kept by macOS and by the T2 chip, a little apart in time.
        var kept: [PanicReport] = []
        for report in reports.sorted(by: { $0.date > $1.date })
        where !kept.contains(where: { $0.summary == report.summary && abs($0.date.timeIntervalSince(report.date)) < 600 }) {
            kept.append(report)
        }
        return kept
    }

    /// Shutdown causes from the unified log over the last `days` days (slow: runs `log show`).
    public static func shutdownEvents(days: Int = 30) -> [ShutdownEvent] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = ["show", "--last", "\(days)d", "--style", "ndjson",
                             "--predicate", "eventMessage CONTAINS \"Previous shutdown cause\""]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ShutdownEvent.parse(ndjson: String(decoding: data, as: UTF8.self)).sorted { $0.date > $1.date }
    }
}
