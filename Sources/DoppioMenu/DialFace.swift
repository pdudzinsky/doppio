import Foundation

/// The time window's clock face, one turn a day: noon at the top, 18:00 on the right, midnight at the bottom,
/// 06:00 on the left; later is clockwise. A limit is 1 minute to 24 hours, so one turn is the whole range and
/// every end time has one place. Angles are in radians with +y pointing down, as in the dial's flipped view.
public enum DialFace {
    /// The angle of a time of day (minutes since midnight): −π/2 (up) at noon.
    public static func angle(minuteOfDay: Double) -> Double {
        -Double.pi / 2 + (minuteOfDay - 720) / 1440 * 2 * Double.pi
    }

    /// The time of day at an angle, in 0 ..< 1440 minutes (not snapped).
    public static func minuteOfDay(angle: Double) -> Double {
        let turns = (angle + Double.pi / 2) / (2 * Double.pi)
        var minute = (720 + turns * 1440).truncatingRemainder(dividingBy: 1440)
        if minute < 0 { minute += 1440 }
        return minute < 1440 ? minute : 0
    }

    /// The time of day of `date` on the face, in minutes, seconds included.
    public static func minuteOfDay(of date: Date, calendar: Calendar) -> Double {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
    }

    /// A time of day rounded to `step` minutes, wrapped into the day (1439.9 snaps to 00:00).
    public static func snapped(_ minuteOfDay: Double, step: Int) -> ClockTime {
        let step = Double(max(1, step))
        return ClockTime(minuteOfDay: Int((minuteOfDay / step).rounded() * step))
    }

    /// The arc's length: minutes along the face from now (seconds included) to `time`, in (0, 1440]. Across a
    /// daylight-saving change the face's distance and the real duration differ by an hour (the face is kept); where
    /// they differ by more than half a day (the next minute is tomorrow's), the duration, clamped to 0 … 1440.
    public static func sweep(to time: ClockTime, now: Date, calendar: Calendar) -> Double {
        var face = (Double(time.minuteOfDay) - minuteOfDay(of: now, calendar: calendar)).truncatingRemainder(dividingBy: 1440)
        if face <= 0 { face += 1440 }
        let duration = MenuText.windowTarget(time, now: now, calendar: calendar).timeIntervalSince(now) / 60
        return abs(duration - face) > 720 ? min(1440, max(0, duration)) : face
    }

    /// The arc, `sweep` minutes long from now, reaches this time of day (the sun at 720, the moon at 0): the
    /// end is tomorrow exactly when it passes the moon.
    public static func covers(_ minuteOfDay: Double, sweep: Double, now: Date, calendar: Calendar) -> Bool {
        var past = (minuteOfDay - Self.minuteOfDay(of: now, calendar: calendar)).truncatingRemainder(dividingBy: 1440)
        if past < 0 { past += 1440 }
        return past <= sweep
    }
}
