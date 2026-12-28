import Foundation

/// Digits typed into the time window's dial, read as a whole after every key: "9" is 9:00, "18" 18:00, "185"
/// 18:50 (the minute still to come), "730" 7:30, "1850" 18:50. A fifth digit starts a new time; a digit no time
/// can continue with is refused. On a 12-hour clock "a" or "p" (`pm`) picks AM or PM; without them an hour that
/// only a 24-hour clock has ("1850", "00") settles it, and otherwise the time that comes first from now.
public struct TypedTime: Equatable, Sendable {
    /// The value before typing began: Delete past the first digit restores it.
    public let before: ClockTime
    public private(set) var digits: [Int] = []
    /// AM (false) or PM (true) from a typed letter; nil when none was typed.
    public var pm: Bool?

    public init(before: ClockTime) {
        self.before = before
    }

    /// What the digits say: the hour, the minute, how many minute digits were typed, and whether the hour is a
    /// 24-hour one on a 12-hour clock (it settles AM or PM).
    public struct Reading: Equatable, Sendable {
        public var hour: Int
        public var minute: Int
        public var minuteDigits: Int
        public var clock24: Bool

        public init(hour: Int, minute: Int, minuteDigits: Int, clock24: Bool) {
            self.hour = hour
            self.minute = minute
            self.minuteDigits = minuteDigits
            self.clock24 = clock24
        }
    }

    public var isEmpty: Bool { digits.isEmpty }
    var isFull: Bool { digits.count == 4 }

    /// The time some digits make, or nil when no time starts like that.
    public static func read(_ d: [Int], twelve: Bool) -> Reading? {
        func hour(_ h: Int, secondDigit: Int) -> Reading? {
            if !twelve { return h <= 23 ? Reading(hour: h, minute: 0, minuteDigits: 0, clock24: false) : nil }
            if (1...12).contains(h) { return Reading(hour: h, minute: 0, minuteDigits: 0, clock24: false) }
            // A 24-hour hour, where the digit cannot start the minutes ("18"), or midnight ("00").
            if h == 0 || (secondDigit > 5 && h <= 23) { return Reading(hour: h, minute: 0, minuteDigits: 0, clock24: true) }
            return nil
        }
        switch d.count {
        case 1:
            return Reading(hour: d[0], minute: 0, minuteDigits: 0, clock24: false)
        case 2:
            if let whole = hour(d[0] * 10 + d[1], secondDigit: d[1]) { return whole }
            return d[1] <= 5 ? Reading(hour: d[0], minute: d[1] * 10, minuteDigits: 1, clock24: false) : nil
        case 3:
            if d[1] <= 5 { return Reading(hour: d[0], minute: d[1] * 10 + d[2], minuteDigits: 2, clock24: false) }
            guard d[2] <= 5, var whole = hour(d[0] * 10 + d[1], secondDigit: d[1]) else { return nil }
            whole.minute = d[2] * 10
            whole.minuteDigits = 1
            return whole
        case 4:
            let h = d[0] * 10 + d[1], minute = d[2] * 10 + d[3]
            guard h <= 23, minute <= 59 else { return nil }
            return Reading(hour: h, minute: minute, minuteDigits: 2, clock24: twelve && (h == 0 || h > 12))
        default:
            return nil
        }
    }

    /// Adds a digit (after four, it starts a new time); false, and nothing added, when no time starts like that.
    public mutating func add(_ digit: Int, twelve: Bool) -> Bool {
        let next = isFull ? [digit] : digits + [digit]
        guard Self.read(next, twelve: twelve) != nil else { return false }
        digits = next
        return true
    }

    public mutating func removeLast() {
        if !digits.isEmpty { digits.removeLast() }
    }

    /// AM or PM came from the keys (a letter, or a 24-hour hour), not from Doppio's guess.
    public func periodTyped(twelve: Bool) -> Bool {
        pm != nil || Self.read(digits, twelve: twelve)?.clock24 == true
    }

    /// How many minute digits were typed (2 when the digits read as nothing).
    public func minuteDigits(twelve: Bool) -> Int { Self.read(digits, twelve: twelve)?.minuteDigits ?? 2 }

    /// The clock time typed; on a 12-hour clock without a typed period or a 24-hour hour, `nearest` picks between
    /// the AM and the PM time.
    public func time(twelve: Bool, nearest: (ClockTime, ClockTime) -> ClockTime) -> ClockTime? {
        guard let reading = Self.read(digits, twelve: twelve) else { return nil }
        let h = reading.hour, minute = reading.minute
        guard twelve else { return ClockTime(hour: h, minute: minute) }
        let am = ClockTime(hour: h % 12, minute: minute), pmTime = ClockTime(hour: h % 12 + 12, minute: minute)
        switch pm {
        case true?: return pmTime
        case false?: return am
        case nil: return reading.clock24 ? ClockTime(hour: h, minute: minute) : nearest(am, pmTime)
        }
    }
}
