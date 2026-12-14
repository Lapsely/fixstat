import Foundation
import MacSensors

public enum DeviceText {
    public static func configuration(_ info: DeviceInfo, ssd: SSDInfo?) -> [(String, String)] {
        var rows: [(String, String)] = [(L("Chip"), info.system.chip)]
        if let p = info.performanceCores, let e = info.efficiencyCores {
            rows.append((L("CPU cores"),
                         L("%lld (%lld performance, %lld efficiency)", p + e, p, e)))
        }
        if let gpu = info.gpuCores { rows.append((L("GPU cores"), Format.number(Double(gpu)))) }
        if let memory = info.memoryBytes { rows.append((L("Memory"), Format.memory(memory))) }
        if let ssd {
            rows.append((L("SSD"), [ssd.capacity.map { Format.bytes($0) }, ssd.model]
                .compactMap { $0 }.joined(separator: " · ")))
        }
        if let firmware = info.firmwareVersion { rows.append((L("Firmware (iBoot)"), firmware)) }
        rows.append((L("macOS"), info.system.osVersion))
        return rows
    }

    /// (title, value, needs attention)
    public static func security(_ info: DeviceInfo) -> [(String, String, Bool)] {
        [
            (L("Activation Lock (Find My)"), state(info.activationLock,
                on: L("On — the owner must turn it off"), off: L("Off")),
             info.activationLock == .on),
            (L("MDM enrollment"), state(info.mdmEnrolled,
                on: L("Enrolled — managed by an organisation"), off: L("Not enrolled")),
             info.mdmEnrolled == .on),
            (L("Automated enrollment (DEP)"), state(info.depEnrolled,
                on: L("Yes"), off: L("No")), info.depEnrolled == .on),
            (L("System Integrity Protection"), state(info.sipEnabled,
                on: L("On"), off: L("Off — modified system")), info.sipEnabled == .off),
            (L("FileVault"), state(info.fileVault,
                on: L("On — the user password is needed to reach the data"), off: L("Off")),
             false),
        ]
    }

    /// Pairing and parts: title, state, needs attention.
    public static func pairing(_ traces: PairingTraces) -> [(String, String, Bool)] {
        traces.items.map { item in (pairingTitle(item.id), pairingState(item), item.problem) }
    }

    static func pairingTitle(_ id: String) -> String {
        switch id {
        case "touchID": return "Touch ID"
        case "trueTone": return "True Tone"
        case "camera": return L("Camera")
        case "lightSensor": return L("Ambient light sensor")
        case "lidAngle": return L("Lid angle sensor")
        default: return id
        }
    }

    static func pairingState(_ item: PairingTraces.Item) -> String {
        switch (item.id, item.status) {
        case ("touchID", .working): return L("Works (fingerprints enrolled)")
        case (_, .working): return L("Works")
        case (_, .notEnrolled): return L("The sensor answers; no fingerprint is enrolled (enroll one to try it)")
        case (_, .lockedOut): return L("Locked after failed attempts (the sensor answers)")
        case ("touchID", .missing):
            return L("Not available — after a board or Touch ID swap it needs Apple's pairing; otherwise the sensor or its cable")
        case ("trueTone", _):
            return L("Not available — a replaced display that is not paired, or the ambient light sensor")
        case ("camera", .missing): return L("Not found — the camera module or the display cable (often after a board or display swap)")
        case ("lightSensor", .missing): return L("Not found — the ambient light sensor or the display cable")
        case ("lidAngle", .missing): return L("Not found — the sensor in the hinge or its cable")
        default: return L("Not found")
        }
    }

    public static func state(_ s: DeviceInfo.SecurityState, on: String, off: String) -> String {
        switch s {
        case .on: on
        case .off: off
        case .unknown: L("unknown")
        }
    }

    /// For pasting into a work order.
    public static func plainText(_ info: DeviceInfo, ssd: SSDInfo?, health: [(String, String, Bool)]) -> String {
        var lines = [info.system.marketingName ?? info.system.model,
                     [info.system.model, info.system.boardTarget, info.partNumber].compactMap { $0 }.joined(separator: " · ")]
        if let serial = info.serial { lines.append(L("Serial %@", serial)) }
        lines.append("")
        lines += configuration(info, ssd: ssd).map { "\($0.0): \($0.1)" }
        lines.append("")
        lines += security(info).map { "\($0.0): \($0.1)" }
        lines.append("")
        lines += health.map { "\($0.0): \($0.1)" }
        return lines.joined(separator: "\n")
    }

    /// Health summary of the device card: (title, value, needs attention).
    public static func healthRows(battery: BatteryInfo?, model: String, modelYear: Int? = nil, reference: PartsReference, ssd: SSDInfo?,
                                  panics: [PanicReport]?, hardwareCheck: HardwareCheck,
                                  thermal: ThermalHistory? = nil) -> [(String, String, Bool)] {
        var rows: [(String, String, Bool)] = []
        if let b = battery {
            let check = PartCheck.battery(b, model: model, modelYear: modelYear, reference: reference)
            var parts = [b.healthPercent.map { Format.percent($0, digits: 1) },
                         b.cycleCount.map { L("%lld cycles", $0) }].compactMap { $0 }
            parts.append(PartText.verdict(check.verdict))
            rows.append((L("Battery"), parts.joined(separator: " · "),
                         (b.healthPercent ?? 100) < 80 || check.verdict == .suspicious))
        }
        if let ssd, ssd.health != nil || ssd.ata != nil {
            let findings = ssd.health.map(SSDText.healthFindings) ?? ssd.ata.map(SSDText.ataFindings) ?? []
            let summary = ssd.healthPercent.map { L("Health %@", Format.percent(Double($0))) }
            let hardDisk = ssd.health == nil && ssd.ata?.isHardDisk == true
            let rating = hardDisk ? ssd.ata?.hardDiskRating.map { L("Health %lld / 100", $0.value) } : nil
            rows.append((hardDisk ? L("Hard disk") : L("SSD"), findings.isEmpty
                         ? ([SSDText.healthGood(hardDisk: hardDisk)] + [summary ?? rating].compactMap { $0 }).joined(separator: " ")
                         : findings.joined(separator: " "), !findings.isEmpty))
        }
        if let panics {
            let recent = panics.filter { $0.date > Date().addingTimeInterval(-30 * 86_400) }
            let memory = CrashText.memoryFinding(recent).flatMap { $0.problem ? L("memory fault suspected") : nil }
            rows.append((L("Kernel panics (30 days)"),
                         recent.isEmpty ? L("none") : ([Format.number(Double(recent.count))] + [memory].compactMap { $0 }).joined(separator: " · "),
                         !recent.isEmpty))
        }
        if let thermal {
            rows.append((L("Overheating (%lld days)", thermal.days), ThermalHistoryText.summary(thermal), thermal.needsAttention))
        }
        if !hardwareCheck.isEmpty {
            rows.append((L("Hardware check"),
                         L("%lld passed · %lld failed · %lld not tested", hardwareCheck.count(.passed),
                           hardwareCheck.count(.failed), hardwareCheck.count(.untested)),
                         hardwareCheck.hasFailures))
        }
        return rows
    }
}
