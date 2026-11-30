import Foundation
import Testing
@testable import MacSensors

@Suite struct CrashHistoryTests {
    static let appleSiliconPanic = """
    {"bug_type":"210","timestamp":"2026-09-20 14:03:11.00 +0300","os_version":"macOS 26.6"}
    {"panicString":"panic(cpu 4 caller 0xfffffe0012345678): SMC PANIC - ASSERTION FAILED\\nDebugger message: panic\\nPanicked task 0xfffffe1: pid 0: kernel_task\\nKernel Extensions in backtrace:\\n","build":"25G83"}
    """

    @Test func parsesAppleSiliconPanic() throws {
        let report = try #require(PanicReport.parse(Self.appleSiliconPanic, fileDate: Date()))
        #expect(report.summary.hasPrefix("panic(cpu 4"))
        #expect(report.area == "smc")
        #expect(report.panickedProcess == "pid 0: kernel_task")
        #expect(abs(report.date.timeIntervalSince1970 - 1_789_902_191) < 1)
    }

    @Test func areaFallsBackToFullText() {
        let text = """
        {"bug_type":"210"}
        {"panicString":"panic(cpu 0 caller 0x1): userspace watchdog timeout: no successful checkins from WindowServer"}
        """
        #expect(PanicReport.parse(text, fileDate: Date())?.area == "watchdog")
    }

    @Test func ignoresOtherReports() {
        let crash = """
        {"bug_type":"309","timestamp":"2026-09-20 14:03:11.00 +0300"}
        {"panicString":"x"}
        """
        #expect(PanicReport.parse(crash, fileDate: Date()) == nil)
        #expect(PanicReport.parse("not json", fileDate: Date()) == nil)
    }

    @Test func readsPanicFilesFromDirectory() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("panic-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.appleSiliconPanic.write(to: dir.appendingPathComponent("panic-full-2026-09-20-140311.0002.panic"),
                                         atomically: true, encoding: .utf8)
        try "ignored".write(to: dir.appendingPathComponent("Something.diag"), atomically: true, encoding: .utf8)
        let panics = CrashHistory.panics(in: [dir])
        #expect(panics.count == 1)
    }

    // The T2 chip's copy of a macOS panic (Intel T2 Macs): header and body shaped like a real report.
    static let bridgePanic = """
    {"caused_by":"macos","macos_version":"Mac OS X 26.7.2 (25G332)","os_version":"Bridge OS 11.0 (24P6005)","bug_type":"210","timestamp":"2026-11-18 14:37:21.00 +0000"}
    {"panicString":"panic(cpu 1 caller 0xfffffff022c686cc): macOS panic detected\\nDebugger message: panic","product":"iBridge2,14","macOSPanicString":"panic(cpu 6 caller 0xffffff80050d5aca): Kernel trap at 0xffffff80050b31e0, type = 13=general protection, registers:\\nRAX: 0x0000000000003f47, RBX: 0x0010000000000000, RCX: 0xffffff9028296fd8\\nR12: 0x00007ff95750c000, R13: 0xfffffe9319b4c860, R14: 0xffffff8b5b498f80, R15: 0xff7fff9501edda60\\n\\nPanicked task 0xffffff94f60e09a0: 5 threads: pid 694: com.apple.WebKit.WebContent\\nBacktrace (CPU 6), panicked thread: 0xffffff9028296fd8, Frame : Return Address\\n0xff7fff8004d0ef60 : 0xffffff8004f59061\\n\\nloaded kexts:\\n|IONVMe!F\\t2.1.0\\n@!AGPUWrangler\\t8.1.12"}
    """

    @Test func readsTheMacOSPanicFromTheT2Copy() throws {
        let report = try #require(PanicReport.parse(Self.bridgePanic, fileDate: Date()))
        #expect(report.summary.contains("Kernel trap"))
        #expect(report.recordedByT2)
        #expect(report.area == nil)
        #expect(report.panickedProcess == "pid 694: com.apple.WebKit.WebContent")
        // R15 is a kernel address with bit 55 cleared; the backtrace is not judged.
        #expect(report.flippedBits == [55])
    }

    @Test func t2PanicOfItsOwn() throws {
        let text = """
        {"caused_by":"bridgeos","os_version":"Bridge OS 11.0 (24P6005)","bug_type":"210"}
        {"panicString":"panic(cpu 0 caller 0x1): x86 global reset detected","product":"iBridge2,14"}
        """
        let report = try #require(PanicReport.parse(text, fileDate: Date()))
        #expect(report.area == "t2")
        #expect(report.summary.contains("x86 global reset"))
    }

    @Test func flippedBits() {
        #expect(PanicReport.flippedBits(in: "[data.kalloc.64]: element modified after free (off:24, val:0x0080000000000000, sz:64") == [55])
        #expect(PanicReport.flippedBits(in: "element modified after free (off:24, val:0x0080000000000001, sz:64").isEmpty)
        let trap = "Kernel trap at 0x1, registers:\nRAX: 0xfffeff8015685350, RBX: 0xffff7f8000001000, RCX: 0xfffffe99fabe8000\nRDX: 0x0c04070b050e0c04, R11: 0x0f0f0f0f0f0f0f0f, CR2: 0xffffffc818a1d000\nBacktrace"
        #expect(PanicReport.flippedBits(in: trap) == [47, 48])
        // Arm64 panics carry signed pointers: no register dump is judged.
        #expect(PanicReport.flippedBits(in: "panic(cpu 4 caller 0xfeff7e0012345678): x0: 0xff7fff9501edda60").isEmpty)
    }

    @Test func t2CopyAndMacOSCopyCountOnce() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("panic-t2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Self.bridgePanic.write(to: dir.appendingPathComponent("panic-full-2026-11-18-143721.0003.ips"), atomically: true, encoding: .utf8)
        let macOSCopy = Self.bridgePanic.replacingOccurrences(of: "14:37:21.00", with: "14:38:02.00")
        try macOSCopy.write(to: dir.appendingPathComponent("Kernel-2026-11-18-143802.panic"), atomically: true, encoding: .utf8)
        #expect(CrashHistory.panics(in: [dir]).count == 1)
    }

    @Test func parsesShutdownCauses() {
        let ndjson = """
        {"timestamp":"2026-09-26 13:12:48.123456+0300","eventMessage":"Previous shutdown cause: -128"}
        {"timestamp":"2026-09-20 09:00:01.000000+0300","eventMessage":"Previous shutdown cause: 5"}
        {"timestamp":"2026-09-20 09:00:01.000000+0300","eventMessage":"unrelated"}
        """
        let events = ShutdownEvent.parse(ndjson: ndjson)
        #expect(events.map(\.code) == [-128, 5])
        #expect(events[0].isFault)
        #expect(!events[1].isFault)
        #expect(events[0].meaning == "unknownCritical")
    }
}
