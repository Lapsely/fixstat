import MacSensors
import Testing
@testable import FixStatCore

/// The panel's battery card warns when macOS asks for service, and only then.
struct BatteryWarningTests {
    @Test(arguments: ["Check Battery", "Fair", "Poor", "Service Recommended", "Something new"])
    func warns(condition: String) {
        #expect(MonitorCore.batteryWarning(MacOSBatteryHealth(condition: condition, maximumCapacity: "74%")) != nil)
    }

    @Test(arguments: ["Good", "Normal", "good", ""])
    func quiet(condition: String) {
        #expect(MonitorCore.batteryWarning(MacOSBatteryHealth(condition: condition, maximumCapacity: "74%")) == nil)
    }

    /// The card names the value macOS gives, untranslated.
    @Test(arguments: ["Check Battery", "Fair", "Poor", "Service Recommended"])
    func macOSOwnWord(condition: String) {
        #expect(PartText.condition(condition) == condition)
    }

    /// Not read yet, or macOS says nothing: no warning.
    @Test func unknown() {
        #expect(MonitorCore.batteryWarning(nil) == nil)
        #expect(MonitorCore.batteryWarning(MacOSBatteryHealth(condition: nil, maximumCapacity: nil)) == nil)
    }
}
