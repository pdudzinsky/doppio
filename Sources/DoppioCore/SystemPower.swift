import Foundation
import IOKit
import IOKit.ps
import notify

/// `pmset -g` output.
public enum Pmset {
    /// SleepDisabled. pmset prints the line only when SystemPowerSettings holds the key, and only
    /// `pmset disablesleep` ever writes it: on a Mac where nobody ran it the line is missing, which
    /// means sleep is not disabled. Nil when the output is not pmset's or the value is unexpected.
    public static func sleepDisabled(fromPmsetG output: String) -> Bool? {
        var isPmsetOutput = false
        for line in output.split(separator: "\n") {
            if line.hasPrefix("Currently in use:") || line.hasPrefix("System-wide power settings:") {
                isPmsetOutput = true
            }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "SleepDisabled" {
                switch parts[1] {
                case "1": return true
                case "0": return false
                default: return nil
                }
            }
        }
        return isPmsetOutput ? false : nil
    }
}

/// The lid, from IOPMrootDomain.
public enum Clamshell {
    public static func read() -> (closed: Bool, causesSleep: Bool) {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return (false, false) }
        defer { IOObjectRelease(root) }
        return (registryBool(root, "AppleClamshellState") ?? false,
                registryBool(root, "AppleClamshellCausesSleep") ?? false)
    }
}

func registryValue(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

func registryBool(_ entry: io_registry_entry_t, _ key: String) -> Bool? {
    (registryValue(entry, key) as? NSNumber)?.boolValue
}

/// Battery, thermal pressure and lid, read the way the guards need them.
public final class SystemPowerReader: PowerReading {
    private let thermalToken: Int32
    private let thermalOK: Bool

    public init() {
        var token: Int32 = 0
        thermalOK = notify_register_check("com.apple.system.thermalpressurelevel", &token) == 0
        thermalToken = token
    }

    public func snapshot() -> PowerSnapshot {
        var s = PowerSnapshot()
        readPowerSources(into: &s)
        readSmartBattery(into: &s)
        if IOPSGetBatteryWarningLevel() != kIOPSLowBatteryWarningNone { s.batteryWarning = true }
        if thermalOK {
            var level: UInt64 = 0
            if notify_get_state(thermalToken, &level) == 0 { s.thermalLevel = Int(level) }
        }
        let lid = Clamshell.read()
        s.lidClosed = lid.closed
        s.clamshellCausesSleep = lid.causesSleep
        return s
    }

    private func readPowerSources(into s: inout PowerSnapshot) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject] else { return }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            s.onBattery = description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            if let current = description[kIOPSCurrentCapacityKey] as? Int,
               let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 {
                s.batteryPercent = Int((Double(current) * 100 / Double(max)).rounded())
            }
            if s.onBattery, let minutes = description[kIOPSTimeToEmptyKey] as? Int, minutes > 0 {
                s.timeToEmptyMinutes = minutes
            }
        }
    }

    private func readSmartBattery(into s: inout PowerSnapshot) {
        let battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard battery != 0 else { return }
        defer { IOObjectRelease(battery) }
        if let raw = (registryValue(battery, "Temperature") as? NSNumber)?.intValue {
            s.batteryTemperatureC = Guards.celsius(fromSmartBattery: raw)
        }
        if registryBool(battery, "AtCriticalLevel") == true { s.batteryWarning = true }
    }
}
