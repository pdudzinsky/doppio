import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// The time window's dial: its texts, its face, the range its keys stay in, and typed times. Now is Monday
/// 14 December 2026, 15:08:00 in Warsaw.
@Suite struct DialTextTests {
    typealias F = Fixture

    @Test func dayAboveTheTime() {
        #expect(F.pl.dialDay(target: F.date(15, 7, 30), now: F.now) == "Jutro")
        #expect(F.pl.dialDayCaption(target: F.date(15, 7, 30), now: F.now) == "JUTRO")
        #expect(F.en.dialDay(target: F.date(14, 18, 50), now: F.now) == "Today")
        #expect(F.en.dialDayCaption(target: F.date(14, 18, 50), now: F.now) == "TODAY")
        // Capitals in the language's locale: Polish words in a Turkish region get no dotted İ.
        #expect(F.text(.pl, "tr_TR").dialDayCaption(target: F.date(14, 18, 50), now: F.now) == "DZISIAJ")
    }

    @Test func timeInTheMiddle() {
        #expect(F.pl.dialTime(F.date(15, 7, 30)) == "07:30")
        #expect(F.en.dialTime(F.date(15, 7, 30)) == "7:30\u{202F}AM")
        #expect(F.text(.en, "en_PL").dialTime(F.date(14, 18, 50)) == "18:50")
    }

    @Test func spokenValue() {
        #expect(F.en.spokenDialValue(target: F.date(14, 18, 50), now: F.now) == "6:50\u{202F}PM, Today, in 3 hours, 42 minutes")
        #expect(F.pl.spokenDialValue(target: F.date(14, 18, 50), now: F.now) == "18:50, Dzisiaj, za 3 godziny i 42 minuty")
    }

    @Test func periods() {
        #expect(F.en.dialPeriods?.am == "AM")
        #expect(F.en.dialPeriods?.pm == "PM")
        #expect(F.pl.dialPeriods == nil)
        #expect(F.text(.en, "en_GB").dialPeriods == nil)
        #expect(F.text(.en, "en_PL").dialPeriods == nil)
    }

    @Test func numerals() {
        let day = [180, 360, 540, 900, 1080, 1260]
        for text in [F.pl, F.text(.en, "en_GB")] {
            #expect(text.dialNumerals.map(\.minuteOfDay) == day)
            #expect(text.dialNumerals.map(\.label) == ["3", "6", "9", "15", "18", "21"])
            #expect(text.dialNumerals.allSatisfy { $0.period == nil })
        }
        let us = F.en.dialNumerals
        #expect(us.map(\.minuteOfDay) == day)
        #expect(us.map(\.label) == ["3", "6", "9", "3", "6", "9"])
        #expect(us.map(\.period) == [nil, "AM", nil, nil, "PM", nil])
    }

    /// Quoted literals in a pattern are not fields: "HH 'h' mm" has no day period, "h:mm a" has one.
    @Test func patternLetters() {
        #expect(MenuText.patternLetters("HH 'h' mm") == ["H", "H", "m", "m"])
        #expect(MenuText.patternLetters("h:mm\u{202F}a") == ["h", "m", "m", "a"])
        #expect(MenuText.patternLetters("'o''clock' H") == ["H"])
    }
}

@Suite struct DialFaceTests {
    typealias F = Fixture

    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    @Test func angles() {
        for (minute, x, y) in [(720.0, 0.0, -1.0), (1080, 1, 0), (0, 0, 1), (360, -1, 0)] {
            let angle = DialFace.angle(minuteOfDay: minute)
            #expect(near(cos(angle), x) && near(sin(angle), y), "\(minute)")
        }
        for minute in [0, 1, 359.5, 720, 1439.5] {
            let back = DialFace.minuteOfDay(angle: DialFace.angle(minuteOfDay: minute))
            #expect(near(back, minute), "\(minute): \(back)")
        }
        // Any angle, also from atan2 (−π … π), reads as a time of day.
        #expect(near(DialFace.minuteOfDay(angle: .pi), 360))
        #expect(near(DialFace.minuteOfDay(angle: -.pi), 360))
        #expect(near(DialFace.minuteOfDay(angle: .pi / 2), 0))
    }

    @Test func snapping() {
        #expect(DialFace.snapped(1012.4, step: 5) == ClockTime(hour: 16, minute: 50))
        #expect(DialFace.snapped(1012.6, step: 5) == ClockTime(hour: 16, minute: 55))
        #expect(DialFace.snapped(1012.4, step: 1) == ClockTime(hour: 16, minute: 52))
        #expect(DialFace.snapped(1439.9, step: 5) == ClockTime(hour: 0, minute: 0))
    }

    @Test func sweep() {
        func sweep(_ hour: Int, _ minute: Int, now: Date = F.now) -> Double {
            DialFace.sweep(to: ClockTime(hour: hour, minute: minute), now: now, calendar: F.calendar)
        }
        #expect(sweep(18, 50) == 222)
        #expect(sweep(7, 30) == 982)
        #expect(sweep(15, 9) == 1)
        #expect(sweep(15, 8) == 1440)
        // Seconds count: 30 s past 15:08, 15:09 is less than a minute away and so tomorrow's.
        let late = F.date(14, 15, 8, 30)
        #expect(sweep(15, 9, now: late) == 1440)
        #expect(sweep(15, 8, now: late) == 1439.5)
        #expect(sweep(15, 10, now: late) == 1.5)
    }

    @Test func sunAndMoon() {
        func covered(_ minuteOfDay: Double, _ hour: Int, _ minute: Int) -> Bool {
            let sweep = DialFace.sweep(to: ClockTime(hour: hour, minute: minute), now: F.now, calendar: F.calendar)
            return DialFace.covers(minuteOfDay, sweep: sweep, now: F.now, calendar: F.calendar)
        }
        #expect(covered(0, 7, 30))
        #expect(!covered(0, 18, 50))
        #expect(!covered(720, 7, 30))
        #expect(covered(720, 14, 45))
    }

    /// The readout says Tomorrow exactly when the arc passes the moon.
    @Test func tomorrowIsPastTheMoon() {
        for minute in stride(from: 0, to: 1440, by: 5) {
            let value = ClockTime(minuteOfDay: minute)
            let sweep = DialFace.sweep(to: value, now: F.now, calendar: F.calendar)
            let target = MenuText.windowTarget(value, now: F.now, calendar: F.calendar)
            let tomorrow = !F.calendar.isDate(target, inSameDayAs: F.now)
            #expect(DialFace.covers(0, sweep: sweep, now: F.now, calendar: F.calendar) == tomorrow, "\(minute)")
        }
    }

    /// The night the clocks go forward (Warsaw, 28 March 2027 at 02:00): the face's distance is kept, an hour
    /// more than the real duration.
    @Test func daylightSavingNight() {
        let now = F.calendar.date(from: DateComponents(year: 2027, month: 3, day: 27, hour: 23))!
        let value = ClockTime(hour: 5, minute: 0)
        #expect(DialFace.sweep(to: value, now: now, calendar: F.calendar) == 360)
        #expect(MenuText.windowTarget(value, now: now, calendar: F.calendar).timeIntervalSince(now) == 5 * 3600)
    }

    @Test func clockTimeFromAMinuteOfTheDay() {
        #expect(ClockTime(minuteOfDay: 1130) == ClockTime(hour: 18, minute: 50))
        #expect(ClockTime(minuteOfDay: 1440) == ClockTime(hour: 0, minute: 0))
        #expect(ClockTime(minuteOfDay: -5) == ClockTime(hour: 23, minute: 55))
        #expect(ClockTime(minuteOfDay: 2890) == ClockTime(hour: 0, minute: 10))
        #expect(ClockTime(hour: 18, minute: 50).minuteOfDay == 1130)
    }
}

@Suite struct WindowStepTests {
    typealias F = Fixture

    private func step(_ hour: Int, _ minute: Int, _ minutes: Int, now: Date = F.now) -> ClockTime? {
        MenuText.windowStep(ClockTime(hour: hour, minute: minute), by: minutes, now: now, calendar: F.calendar)
    }

    private func t(_ hour: Int, _ minute: Int) -> ClockTime { ClockTime(hour: hour, minute: minute) }

    @Test func plainSteps() {
        #expect(step(18, 50, 5) == t(18, 55))
        #expect(step(18, 52, 5) == t(18, 55))
        #expect(step(18, 52, -5) == t(18, 50))
        #expect(step(18, 50, 60) == t(19, 50))
        #expect(step(18, 50, 1) == t(18, 51))
        #expect(step(18, 50, -1) == t(18, 49))
        #expect(step(23, 58, 5) == t(0, 0))
    }

    /// The latest end: 15:05 tomorrow on the 5-minute grid, 15:08 on the 1-minute one.
    @Test func stopsAtTheLatestEnd() {
        #expect(step(15, 0, 5) == t(15, 5))
        #expect(step(15, 5, 5) == nil)
        #expect(step(15, 3, 5) == t(15, 5))
        #expect(step(14, 30, 60) == t(15, 5))
        #expect(step(15, 7, 1) == t(15, 8))
        #expect(step(15, 8, 1) == nil)
        // The clamp would move it earlier.
        #expect(step(15, 7, 5) == nil)
        // In the day's last minute 00:00 is the coming midnight, under a minute away: never the end of a step.
        let lastMinute = F.date(14, 23, 59, 30)
        #expect(step(23, 50, 5, now: lastMinute) == t(23, 55))
        #expect(step(23, 55, 5, now: lastMinute) == nil)
        #expect(step(23, 59, 1, now: lastMinute) == nil)
    }

    /// The earliest end: 15:10 today on the 5-minute grid, 15:09 on the 1-minute one.
    @Test func stopsAtTheEarliestEnd() {
        #expect(step(15, 20, -5) == t(15, 15))
        #expect(step(15, 10, -5) == nil)
        #expect(step(15, 40, -60) == t(15, 10))
        #expect(step(15, 12, -5) == t(15, 10))
        #expect(step(15, 9, -1) == nil)
        // In the day's last minute 00:00 is under a minute away: the earliest ends are 00:05 and 00:01.
        let lastMinute = F.date(14, 23, 59, 30)
        #expect(step(0, 10, -5, now: lastMinute) == t(0, 5))
        #expect(step(0, 5, -5, now: lastMinute) == nil)
        #expect(step(0, 1, -1, now: lastMinute) == nil)
    }

    @Test func earliest() {
        func earliest(_ now: Date, _ grid: Int) -> ClockTime { MenuText.windowEarliest(now: now, calendar: F.calendar, grid: grid) }
        #expect(earliest(F.now, 5) == t(15, 10))
        #expect(earliest(F.now, 1) == t(15, 9))
        #expect(earliest(F.date(14, 15, 8, 30), 5) == t(15, 10))
        #expect(earliest(F.date(14, 15, 8, 30), 1) == t(15, 10))
        #expect(earliest(F.date(14, 23, 58, 30), 5) == t(0, 0))
        #expect(earliest(F.date(14, 23, 59, 30), 5) == t(0, 5))
        #expect(earliest(F.date(14, 23, 59, 30), 1) == t(0, 1))
        #expect(MenuText.windowEarliest(now: F.now, calendar: F.calendar) == t(15, 10))
        // 90 s away, tomorrow's date.
        let target = MenuText.windowTarget(t(0, 0), now: F.date(14, 23, 58, 30), calendar: F.calendar)
        #expect(target == F.date(15, 0, 0))
    }

    @Test func latest() {
        func latest(_ now: Date, _ grid: Int) -> ClockTime { MenuText.windowLatest(now: now, calendar: F.calendar, grid: grid) }
        #expect(latest(F.now, 5) == t(15, 5))
        #expect(latest(F.now, 1) == t(15, 8))
        #expect(latest(F.date(14, 15, 8, 30), 5) == t(15, 5))
        #expect(latest(F.date(14, 15, 8, 30), 1) == t(15, 9))
        #expect(latest(F.date(14, 15, 9, 30), 5) == t(15, 10))
        #expect(latest(F.date(14, 15, 10), 5) == t(15, 10))
        // 24 hours and 30 seconds: as long as windowTarget allows.
        let now = F.date(14, 15, 8, 30)
        #expect(MenuText.windowTarget(t(15, 9), now: now, calendar: F.calendar).timeIntervalSince(now) == 86_430)
        // In the day's last minute 00:00 is the coming midnight, 30 s away (windowTarget): the latest end is the mark
        // before it, tomorrow's 23:55 or 23:59. At 23:59:00 sharp, 00:00 is a whole minute away: the earliest end.
        let lastMinute = F.date(14, 23, 59, 30)
        #expect(MenuText.windowTarget(t(0, 0), now: lastMinute, calendar: F.calendar).timeIntervalSince(lastMinute) == 30)
        #expect(latest(lastMinute, 5) == t(23, 55))
        #expect(latest(lastMinute, 1) == t(23, 59))
        #expect(latest(F.date(14, 23, 59), 1) == t(23, 59))
        #expect(MenuText.windowEarliest(now: F.date(14, 23, 59), calendar: F.calendar, grid: 1) == t(0, 0))
    }

    static let nows = [Fixture.now, Fixture.date(14, 15, 8, 30), Fixture.date(14, 23, 58, 30), Fixture.date(14, 23, 59, 30),
                       Fixture.date(14, 15, 9, 30), Fixture.date(14, 15, 10)]

    /// Every time on the grid that makes a limit (at least a minute away) lies between the two ends, and every step
    /// moves the end the way it was asked to, never under a minute away.
    @Test(arguments: nows)
    func theEndsBoundTheRange(_ now: Date) {
        // A calendar of its own: a Calendar serialises its calls, and the cases run side by side.
        let calendar = F.calendar("pl_PL")
        let targets = (0..<1440).map { MenuText.windowTarget(ClockTime(minuteOfDay: $0), now: now, calendar: calendar) }
        func target(_ time: ClockTime) -> Date { targets[time.minuteOfDay] }
        var outside: [String] = []
        for grid in [1, 5] {
            let first = target(MenuText.windowEarliest(now: now, calendar: calendar, grid: grid))
            let last = target(MenuText.windowLatest(now: now, calendar: calendar, grid: grid))
            // Both ends are limits: 1 minute to 24 hours (and the seconds windowTarget adds).
            for end in [first, last] {
                #expect(end.timeIntervalSince(now) >= 60 && end.timeIntervalSince(now) <= 86_400 + 59, "grid \(grid)")
            }
            // 00:00 in the day's last minute is the coming midnight, under a minute away: no limit, outside the range.
            for minute in stride(from: 0, to: 1440, by: grid)
            where targets[minute].timeIntervalSince(now) >= 60 && !(first <= targets[minute] && targets[minute] <= last) {
                outside.append("grid \(grid): \(minute)")
            }
        }
        #expect(outside.isEmpty, "\(outside.prefix(5))")
        // Every step from every minute within an hour and ten minutes of now, where the steps meet the ends, and
        // from every 7th minute of the rest of the day (7 is prime to 5 and 60: every place on the grids).
        let nowMinute = ClockTime(now, calendar: calendar).minuteOfDay
        let nearNow = Set((nowMinute - 70...nowMinute + 70).map { ($0 + 1440) % 1440 })
        let minutes = nearNow.union(stride(from: 0, to: 1440, by: 7)).sorted()
        var wrong: [String] = []
        for minute in minutes {
            for step in [1, -1, 5, -5, 60, -60] {
                guard let next = MenuText.windowStep(ClockTime(minuteOfDay: minute), by: step, now: now,
                                                     calendar: calendar) else { continue }
                let moved = target(next).timeIntervalSince(targets[minute])
                if step > 0 ? moved <= 0 : moved >= 0 { wrong.append("\(minute) by \(step)") }
                if target(next).timeIntervalSince(now) < 60 { wrong.append("\(minute) by \(step): under a minute") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.prefix(5))")
    }
}

@Suite struct TypedTimeTests {
    typealias F = Fixture

    private func reading(_ digits: [Int], twelve: Bool = false) -> TypedTime.Reading? {
        TypedTime.read(digits, twelve: twelve)
    }

    private func r(_ hour: Int, _ minute: Int, digits: Int, clock24: Bool = false) -> TypedTime.Reading {
        TypedTime.Reading(hour: hour, minute: minute, minuteDigits: digits, clock24: clock24)
    }

    private func typed(_ digits: [Int], twelve: Bool = false) -> TypedTime {
        var typed = TypedTime(before: ClockTime(hour: 18, minute: 50))
        for digit in digits { _ = typed.add(digit, twelve: twelve) }
        return typed
    }

    private func sooner(_ a: ClockTime, _ b: ClockTime) -> ClockTime {
        MenuText.windowSooner(a, b, now: F.now, calendar: F.calendar)
    }

    @Test func twentyFourHours() {
        #expect(reading([9]) == r(9, 0, digits: 0))
        #expect(reading([1, 8]) == r(18, 0, digits: 0))
        #expect(reading([1, 8, 5]) == r(18, 50, digits: 1))
        #expect(reading([7, 3, 0]) == r(7, 30, digits: 2))
        #expect(reading([1, 8, 5, 0]) == r(18, 50, digits: 2))
        #expect(reading([2, 4]) == r(2, 40, digits: 1))
        #expect(reading([2, 4, 6]) == r(2, 46, digits: 2))
        #expect(reading([9, 9]) == nil)
    }

    @Test func addingAndRemoving() {
        var time = typed([7])
        let refused = time.add(7, twelve: false)
        #expect(!refused)
        #expect(time.digits == [7])
        time = typed([1, 8, 5, 0])
        let fifth = time.add(7, twelve: false)
        #expect(fifth)
        #expect(time.digits == [7])
        time = typed([1, 8, 5])
        #expect(time.time(twelve: false, nearest: sooner) == ClockTime(hour: 18, minute: 50))
        #expect(time.minuteDigits(twelve: false) == 1)
        time.removeLast()
        time.removeLast()
        #expect(!time.isEmpty)
        time.removeLast()
        #expect(time.isEmpty)
        #expect(time.before == ClockTime(hour: 18, minute: 50))
    }

    @Test func twelveHours() {
        #expect(reading([1, 8], twelve: true) == r(18, 0, digits: 0, clock24: true))
        #expect(reading([0, 0], twelve: true) == r(0, 0, digits: 0, clock24: true))
        #expect(reading([1, 3], twelve: true) == r(1, 30, digits: 1))
        #expect(reading([1, 3, 5], twelve: true) == r(1, 35, digits: 2))
        #expect(reading([1, 3, 3, 0], twelve: true) == r(13, 30, digits: 2, clock24: true))
        #expect(reading([0, 0, 3, 0], twelve: true) == r(0, 30, digits: 2, clock24: true))
        #expect(reading([1, 1, 3, 0], twelve: true) == r(11, 30, digits: 2))
    }

    @Test func amOrPm() {
        var time = typed([7, 3, 0], twelve: true)
        // 19:30 today comes before 07:30 tomorrow.
        #expect(time.time(twelve: true, nearest: sooner) == ClockTime(hour: 19, minute: 30))
        #expect(!time.periodTyped(twelve: true))
        time.pm = false
        #expect(time.time(twelve: true, nearest: sooner) == ClockTime(hour: 7, minute: 30))
        #expect(time.periodTyped(twelve: true))
        time.pm = true
        #expect(time.time(twelve: true, nearest: sooner) == ClockTime(hour: 19, minute: 30))
        // 12: midnight comes before noon tomorrow.
        #expect(typed([1, 2], twelve: true).time(twelve: true, nearest: sooner) == ClockTime(hour: 0, minute: 0))
        #expect(typed([1, 8], twelve: true).periodTyped(twelve: true))
        #expect(typed([1, 8], twelve: true).time(twelve: true, nearest: sooner) == ClockTime(hour: 18, minute: 0))
    }

    @Test func soonerOfTwo() {
        #expect(sooner(ClockTime(hour: 7, minute: 30), ClockTime(hour: 19, minute: 30)) == ClockTime(hour: 19, minute: 30))
        #expect(sooner(ClockTime(hour: 15, minute: 30), ClockTime(hour: 3, minute: 30)) == ClockTime(hour: 15, minute: 30))
    }
}
