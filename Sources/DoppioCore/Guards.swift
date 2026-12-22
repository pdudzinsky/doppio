import Foundation

/// Fixed thresholds: Doppio has no setting for them.
public enum GuardLimits {
    public static let minPercent = 20
    public static let enablePercent = 25
    public static let minTimeToEmptyMinutes = 30
    public static let maxTemperatureC = 45.0
    public static let thermalHeavy = 2
    public static let thermalTrapping = 3
    public static let heavyHoldSeconds: TimeInterval = 60
}

/// With SleepDisabled=1 macOS does not sleep on overheating or a critical battery, so these
/// end Stay Awake instead. They run in the daemon, also when the app is gone.
public enum Guards {
    /// AppleSmartBattery "Temperature" is in Smart Battery format (0.1 K).
    /// A reading outside 0–80 °C is ignored.
    public static func celsius(fromSmartBattery raw: Int) -> Double? {
        guard (2732...3532).contains(raw) else { return nil }
        return Double(raw) / 10 - 273.15
    }

    /// Why Stay Awake must end now, or nil. `heavySince`: when thermal pressure reached Heavy.
    public static func tripReason(_ p: PowerSnapshot, heavySince: Date?, now: Date) -> GuardTrip? {
        if p.thermalLevel >= GuardLimits.thermalTrapping { return .overheated }
        if p.lidClosed, p.thermalLevel >= GuardLimits.thermalHeavy, let since = heavySince,
           now.timeIntervalSince(since) >= GuardLimits.heavyHoldSeconds {
            return .overheated
        }
        if let t = p.batteryTemperatureC, t >= GuardLimits.maxTemperatureC {
            return .batteryHot(limitCelsius: GuardLimits.maxTemperatureC)
        }
        if p.batteryWarning { return .batteryCritical }
        guard p.onBattery else { return nil }
        if let pct = p.batteryPercent, pct < GuardLimits.minPercent {
            return .batteryLow(percent: pct, limitPercent: GuardLimits.minPercent)
        }
        if let tte = p.timeToEmptyMinutes, tte < GuardLimits.minTimeToEmptyMinutes {
            return .batteryTimeLow(limitMinutes: GuardLimits.minTimeToEmptyMinutes)
        }
        return nil
    }

    /// Why Stay Awake cannot be turned on now, or nil. The level check comes first, so a guard's batteryLow
    /// never shows up here.
    public static func enableBlocker(_ p: PowerSnapshot, now: Date) -> HelperState.EnableBlocker? {
        if p.onBattery, let pct = p.batteryPercent, pct < GuardLimits.enablePercent {
            return .batteryBelowEnable(percent: pct, requiredPercent: GuardLimits.enablePercent)
        }
        return tripReason(p, heavySince: nil, now: now).map(HelperState.EnableBlocker.guardTrip)
    }
}
