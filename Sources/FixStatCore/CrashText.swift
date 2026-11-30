import Foundation
import MacSensors

public enum CrashText {
    public static func shutdownMeaning(_ id: String?) -> String {
        switch id {
        case "normal": L("Normal shutdown")
        case "hardShutdown": L("Power button held (forced shutdown)")
        case "powerLoss": L("Power lost")
        case "overTemperature": L("Temperature limit exceeded (several sensors)")
        case "batteryEmpty": L("Battery empty")
        case "smcWatchdog": L("SMC / power management watchdog")
        case "watchdog": L("Watchdog — often logic board or RAM")
        case "memoryTemperature": L("Memory temperature limit exceeded")
        case "batteryTemperature": L("Battery temperature limit exceeded")
        case "adapterCommunication": L("Communication problem with the power adapter")
        case "adapterCurrent": L("Wrong current from the power adapter")
        case "batteryCurrent": L("Wrong current from the battery")
        case "proximityTemperature": L("Proximity sensor temperature exceeded")
        case "cpuTemperature": L("CPU temperature limit exceeded")
        case "powerSupplyTemperature": L("Power supply temperature exceeded")
        case "batteryCellVoltage": L("Battery cell under-voltage")
        case "battery": L("Battery problem")
        case "pmuForced": L("Forced shutdown by the PMU")
        case "unknownCritical": L("Unknown critical shutdown — often logic board")
        default: L("Unknown code")
        }
    }

    public static func area(_ id: String) -> String {
        switch id {
        case "smc": L("SMC")
        case "aop": L("Always-On Processor")
        case "thermal": L("Thermal monitor")
        case "sleepwake": L("Sleep / wake")
        case "watchdog": L("Watchdog")
        case "ssd": L("SSD controller")
        case "display": L("Display")
        case "gpu": L("GPU")
        case "i2c": L("I2C bus")
        case "power": L("Power management")
        case "usb": L("USB-C / ports")
        case "wireless": L("Wi-Fi / Bluetooth")
        case "t2": L("T2 chip")
        default: id
        }
    }

    /// "One bit off (bit 55)" for a panic with flipped bits, nil otherwise.
    public static func flippedBitsTag(_ panic: PanicReport) -> String? {
        let bits = panic.flippedBits
        guard !bits.isEmpty else { return nil }
        let list = bits.map { String($0) }.joined(separator: ", ")
        return bits.count == 1 ? L("One bit off (bit %@)", list) : L("One bit off (bits %@)", list)
    }

    /// What the panics together say about memory: panics whose values are one bit away from valid ones.
    /// Nil when none has such a value; `problem` when two or more do.
    public static func memoryFinding(_ panics: [PanicReport]) -> (text: String, problem: Bool)? {
        let flipped = panics.filter { !$0.flippedBits.isEmpty }
        guard !flipped.isEmpty else { return nil }
        let bits = Set(flipped.flatMap(\.flippedBits)).sorted().map { String($0) }.joined(separator: ", ")
        if flipped.count == 1 {
            return (L("One panic holds a value that is one bit away from a valid one (bit %@). That can be a memory fault (RAM, its supply or the memory controller), but a single one can also be a software bug.", bits), false)
        }
        return (L("%1$lld panics hold values that are one bit away from valid ones (bits %2$@). That is typical of a memory fault (RAM, its supply or the memory controller), not of software: run a memory test and check the memory supply rails.", flipped.count, bits), true)
    }
}
