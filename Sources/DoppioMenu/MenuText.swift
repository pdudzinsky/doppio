import DoppioCore
import Foundation

/// Every text that the status item, the menu, its windows, its alerts and VoiceOver show or say, in one language
/// (Language: the words of English or Polish) with one formatting locale and calendar (clock times and dates in
/// the user's region and time zone). It holds the rules behind the texts, the same in every language: which words
/// a helper code gets (what ended Stay Awake, what blocks it, why a command was refused), the remedies, the ends
/// and the durations; and the language-free rules of the menu (the battery estimate, the time window's target and
/// start, the extension). The only source of UI copy in the app.
public struct MenuText: Sendable {
    static let nbsp = "\u{00A0}"

    /// The command that restores sleep: the same in every language.
    public static let recoveryCommand = "sudo pmset -a disablesleep 0"

    public let language: Language
    let words: any Words
    let formats: Formats

    /// `locale` formats clock times, dates and the time window's picker; `calendar` decides today and tomorrow.
    public init(_ language: Language, locale: Locale, calendar: Calendar) {
        self.language = language
        words = language.words
        formats = Formats(locale: locale, calendar: calendar)
    }

    public var locale: Locale { formats.locale }
    public var calendar: Calendar { formats.calendar }

    /// Said as the language says a header text that has no spoken form of its own.
    func said(_ text: String) -> Phrase { Phrase(text, spoken: words.spoken(text)) }

    // MARK: Texts the app's own code shows

    public var quit: String { words.quit }
    public var recoveryGuide: String { words.recoveryGuide }
    public var ok: String { words.ok }
    public var cancel: String { words.cancel }
    public var fileMenu: String { words.fileMenu }
    public var editMenu: String { words.editMenu }
    public var close: String { words.close }
    public var copy: String { words.copy }
    public var selectAll: String { words.selectAll }
    /// The recovery window's text when the guide is missing from the bundle.
    public var guideMissing: String { words.guideMissing(command: Self.recoveryCommand) }
    /// The label above the guide's other sections.
    public var otherSituations: String { words.otherSituations }
    /// The button that opens Terminal (and passes it nothing).
    public var openTerminal: String { words.openTerminal }
    /// A copy button just after its click; before it says `copy`.
    public var copied: String { words.copied }
    /// A copy button's VoiceOver label.
    public func copyLabel(_ command: String) -> String { words.copyCommandLabel(command) }

    /// What VoiceOver says once a command is on the clipboard: the recovery command by name, any other as a command.
    public func copiedAnnouncement(_ command: String) -> String {
        command == Self.recoveryCommand ? words.announceCopied : words.announceCommandCopied
    }

    // MARK: The presets

    /// The limits the submenu offers, in hours.
    static let presetHours = [1, 2, 4]

    // MARK: What ended Stay Awake (HelperState.Notice)

    /// A guard's reason: in a notice ("Ended: battery at 19%") and in a refusal ("Stay Awake isn’t available: …").
    func tripReason(_ trip: GuardTrip) -> Phrase {
        switch trip {
        case .batteryLow(let pct, _): said(words.reasonBatteryAt(pct))
        case .batteryTimeLow(let minutes): words.reasonLowTime(minutes: minutes)
        case .batteryCritical: said(words.reasonBatteryCritical)
        case .batteryHot: said(words.reasonBatteryTooHot)
        case .overheated: said(words.reasonMacTooHot)
        }
    }

    /// The reason a notice row shows after "Ended: ", and VoiceOver says when the notice arrives.
    func noticeReason(_ notice: HelperState.Notice) -> Phrase {
        switch notice {
        case .guardTrip(let trip): tripReason(trip)
        case .helperCrashed: said(words.reasonHelperCrashed)
        case .systemRestarted: said(words.reasonRestarted)
        case .helperStopped: said(words.reasonHelperStopped)
        case .appGone: said(words.reasonAppGone)
        case .restoredByAnotherProgram: said(words.reasonRestoredByAnotherApp)
        case .unknown: said(words.reasonUnknown)
        }
    }

    /// The notice row's remedy while a blocker of the same cause still stops turning Stay Awake on, or nil.
    func noticeRemedy(_ notice: HelperState.Notice, whileBlockedBy blocker: HelperState.EnableBlocker?) -> String? {
        guard let blocker, blocker.cause == notice.cause else { return nil }
        switch notice.cause {
        case .battery: return words.noticeRemedyBattery
        case .heat: return words.noticeRemedyHeat
        case .batteryHeat: return words.noticeRemedyBatteryHeat
        case .crash, .info: return nil
        }
    }

    /// The kind of cause behind a notice or a blocker: it gives a notice row its style and symbol, and pairs a
    /// notice with its remedy while a blocker of the same kind stays (HelperState.Notice.cause,
    /// HelperState.EnableBlocker.cause).
    enum Cause: Equatable {
        /// The battery guard: low level, too little time left, or the critical level.
        case battery
        case heat
        case batteryHeat
        case crash
        /// Restart, Doppio closed, the helper stopped, another program restored sleep, or a reason this build
        /// cannot read.
        case info
    }

    // MARK: What blocks Stay Awake (HelperState.EnableBlocker)

    /// The header row: title and detail. Nil for the foreign flag, which has its own title and item.
    func blockerRow(_ blocker: HelperState.EnableBlocker) -> (title: Phrase, detail: Phrase)? {
        switch blocker {
        case .batteryBelowEnable(let pct, let required): lowBatteryRow(pct, required: required)
        // Never sent (the level check comes first): the level check's own row.
        case .guardTrip(.batteryLow(let pct, _)): lowBatteryRow(pct, required: GuardLimits.enablePercent)
        case .guardTrip(.overheated): (said(words.blockerMacTooHot), said(words.remedyWaitToCool))
        case .guardTrip(.batteryHot): (said(words.blockerBatteryTooHot), said(words.remedyWaitToCool))
        case .guardTrip(.batteryCritical): (said(words.blockerBatteryCritical), said(words.remedyPlugIn))
        case .guardTrip(.batteryTimeLow(let minutes)): (words.blockerLowTime(minutes: minutes), said(words.remedyPlugIn))
        case .cannotSaveState: (said(words.blockerSaveError), said(words.pointToGuide))
        case .noFlagControl: (said(words.blockerNoControl), said(words.pointToGuide))
        case .unknown: (said(words.blockerUnavailable), said(words.pointToGuide))
        case .foreignFlag: nil
        }
    }

    private func lowBatteryRow(_ pct: Int, required: Int) -> (title: Phrase, detail: Phrase) {
        (said(words.blockerLowBattery(pct, needs: required)), said(words.remedyPlugInOrCharge))
    }

    /// The sentence of a refusal for this reason (an alert's text, before the remedy).
    func blockerSentence(_ blocker: HelperState.EnableBlocker) -> String {
        switch blocker {
        case .batteryBelowEnable(let pct, let required): words.sentenceLowBattery(pct, needs: required)
        case .guardTrip(let trip): words.sentenceUnavailable(reason: tripReason(trip).shown)
        case .foreignFlag: words.sentenceForeignFlag
        case .cannotSaveState: words.sentenceSaveError
        case .noFlagControl: words.sentenceNoControl
        case .unknown: words.refusedWithoutReason
        }
    }

    /// What an alert adds after a refusal for this reason, or nil. The helper's own errors point to the recovery
    /// guide instead (`alert`).
    func blockerRemedy(_ blocker: HelperState.EnableBlocker) -> String? {
        switch blocker {
        case .batteryBelowEnable, .guardTrip(.batteryLow): words.remedyPlugInOrCharge
        case .guardTrip(.overheated): words.remedyMacCool
        case .guardTrip(.batteryHot): words.remedyBatteryCool
        case .guardTrip(.batteryCritical), .guardTrip(.batteryTimeLow): words.remedyPlugIn
        case .foreignFlag: words.remedyChooseRestoreSleep
        case .cannotSaveState, .noFlagControl, .unknown: nil
        }
    }

    // MARK: Battery estimate

    /// From this battery temperature Stay Awake warns; the guard ends it at GuardLimits.maxTemperatureC.
    static let warmBatteryC = 40.0

    /// When the battery guard will end Stay Awake: now + min(tte − 30, tte × (pct − 20) / pct) minutes, rounded
    /// down to 5 minutes. Nil off battery or without a level and a time-to-empty estimate.
    static func batteryCutoff(_ power: PowerSnapshot, now: Date) -> Date? {
        guard power.onBattery, let pct = power.batteryPercent, pct > 0, let tte = power.timeToEmptyMinutes else { return nil }
        let minutes = min(Double(tte - GuardLimits.minTimeToEmptyMinutes),
                          Double(tte) * Double(pct - GuardLimits.minPercent) / Double(pct))
        let cutoff = now.addingTimeInterval(minutes * 60).timeIntervalSince1970
        return Date(timeIntervalSince1970: (cutoff / 300).rounded(.down) * 300)
    }

    /// The same, when that is clearly before the end of a time limit: by more than 10 minutes.
    static func batteryCutoff(_ power: PowerSnapshot, before end: Date, now: Date) -> Date? {
        batteryCutoff(power, now: now).flatMap { $0 < end.addingTimeInterval(-600) ? $0 : nil }
    }

    // MARK: Times, ends and durations

    /// A clock time in the formatting locale: "18:50", "6:50 PM".
    func time(_ date: Date) -> String { formats.time(date) }

    /// The end as shown, and as VoiceOver says it: "until 6:50 PM", "until 10:48 AM tomorrow",
    /// "until Thu, Dec 17 at 9:05 AM" (spoken "until Thursday, December 17 at 9:05 AM"); "do 18:50",
    /// "do jutra, 07:30", "do czw. 17 gru, 09:05" (spoken "do czwartku, 17 grudnia, 09:05").
    func end(_ end: Date, now: Date) -> Phrase {
        let time = formats.time(end)
        if calendar.isDate(end, inSameDayAs: now) { return Phrase(words.untilToday(time)) }
        if formats.isTomorrow(end, now) { return Phrase(words.untilTomorrow(time)) }
        return Phrase(words.untilLater(end, time: time, formats), spoken: words.spokenUntilLater(end, time: time, formats))
    }

    public func until(_ end: Date, now: Date) -> String { self.end(end, now: now).shown }
    func spokenUntil(_ end: Date, now: Date) -> String { self.end(end, now: now).spoken }

    /// "3 hr 42 min" / "3 godz. 42 min", rounded up to the minute, with no-break spaces; spoken in full.
    func countdown(_ seconds: TimeInterval) -> Phrase {
        let shown = Formats.countdown(seconds, locale: words.durationLocale)
            .replacingOccurrences(of: " ", with: Self.nbsp)
            .replacingOccurrences(of: "\u{202F}", with: Self.nbsp)
        return Phrase(shown, spoken: Formats.spokenCountdown(seconds, locale: words.durationLocale))
    }

    /// "Extend by 1 Hour": the new end, an hour past the current one (the item's badge shows it).
    public static func extendedEnd(deadline: Date) -> Date {
        deadline.addingTimeInterval(3600)
    }

    /// The duration that "Extend by 1 Hour" sends: from now to `extendedEnd`.
    public static func extendedDuration(deadline: Date, now: Date) -> TimeInterval {
        extendedEnd(deadline: deadline).timeIntervalSince(now)
    }

    // MARK: The time window ("Until a Specific Time…")

    public func limitWindowTitle(noSleep: Bool) -> String { noSleep ? words.changeLimit : words.startWithLimit }
    public func limitWindowCommit(noSleep: Bool) -> String { noSleep ? words.commitChange : words.commitStart }
    /// The dial's VoiceOver label: "End time" / "Do godziny".
    public var limitWindowFieldLabel: String { words.limitWindowFieldLabel }

    /// "Currently until 6:50 PM", "Currently no time limit" (only in "Change Time Limit").
    public func currentLimit(_ deadline: Date?, now: Date) -> String {
        deadline.map { words.currentUntil(until($0, now: now)) } ?? words.currentNoLimit
    }

    /// Today at the chosen hour and minute, or tomorrow when that is earlier than a minute from now: always
    /// 1 min to 24 h ahead.
    public static func windowTarget(_ time: ClockTime, now: Date, calendar: Calendar) -> Date {
        let today = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: now) ?? now
        guard today < now.addingTimeInterval(60) else { return today }
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
    }

    /// The value the window opens with: the draft; in "Change Time Limit" with a limit, the current end;
    /// otherwise now + the last limit used (60 min the first time), rounded up to 5 minutes.
    public static func windowStart(draft: ClockTime?, currentEnd: Date?, lastLimitMinutes: Int, now: Date,
                                   calendar: Calendar) -> ClockTime {
        if let draft { return draft }
        if let currentEnd { return ClockTime(currentEnd, calendar: calendar) }
        let minutes = lastLimitMinutes > 0 ? lastLimitMinutes : 60
        let start = now.addingTimeInterval(TimeInterval(minutes * 60)).timeIntervalSince1970
        return ClockTime(Date(timeIntervalSince1970: (start / 300).rounded(.up) * 300), calendar: calendar)
    }

    /// The earliest end the window's keys reach: the first `grid`-minute mark at least a minute from now (a started
    /// second counts as a started minute; past midnight it wraps). Its target is 1 to `grid` + 1 minutes away.
    public static func windowEarliest(now: Date, calendar: Calendar, grid: Int = 5) -> ClockTime {
        let step = max(1, grid)
        let soonest = now.addingTimeInterval(60)
        let minuteStart = calendar.dateInterval(of: .minute, for: soonest)?.start ?? soonest
        var minute = ClockTime(minuteStart, calendar: calendar).minuteOfDay
        if soonest > minuteStart { minute += 1 }
        return ClockTime(minuteOfDay: (minute + step - 1) / step * step)
    }

    /// The latest end the window's keys reach: the `grid`-minute mark just before `windowEarliest`. Its target is
    /// tomorrow's and the longest of the grid: about 24 hours (up to 24 h 59 s, as `windowTarget` allows). In the
    /// day's last minute that mark is 00:00, which `windowTarget` makes the coming midnight, under a minute away: then
    /// the mark before it (tomorrow's 23:55 or 23:59).
    public static func windowLatest(now: Date, calendar: Calendar, grid: Int = 5) -> ClockTime {
        let step = max(1, grid)
        let latest = ClockTime(minuteOfDay: windowEarliest(now: now, calendar: calendar, grid: step).minuteOfDay - step)
        let underAMinute = windowTarget(latest, now: now, calendar: calendar).timeIntervalSince(now) < 60
        return underAMinute ? ClockTime(minuteOfDay: latest.minuteOfDay - step) : latest
    }

    /// One step of the window's keys, scroll wheel and VoiceOver: `minutes` later (or earlier), a 5-minute step from
    /// an off-grid time to the next (or previous) 5-minute mark. A step never wraps across now and never ends under
    /// a minute from now (00:00 in the day's last minute): one that would stops at the latest (or earliest) end, on a
    /// grid of 1 for 1-minute steps and 5 otherwise; nil when the value is already there (the caller beeps).
    public static func windowStep(_ time: ClockTime, by minutes: Int, now: Date, calendar: Calendar) -> ClockTime? {
        guard minutes != 0 else { return nil }
        let later = minutes > 0
        let current = time.minuteOfDay
        var next = current + minutes
        if abs(minutes) == 5, current % 5 != 0 {
            next = later ? (current / 5 + 1) * 5 : current / 5 * 5
        }
        let from = windowTarget(time, now: now, calendar: calendar)
        func movesOn(_ candidate: ClockTime) -> Bool {
            let to = windowTarget(candidate, now: now, calendar: calendar)
            return to.timeIntervalSince(now) >= 60 && (later ? to > from : to < from)
        }
        let candidate = ClockTime(minuteOfDay: next)
        if movesOn(candidate) { return candidate }
        let grid = abs(minutes) == 1 ? 1 : 5
        let end = later ? windowLatest(now: now, calendar: calendar, grid: grid)
            : windowEarliest(now: now, calendar: calendar, grid: grid)
        return movesOn(end) ? end : nil
    }

    /// Of two clock times, the one whose target comes first: a 12-hour time typed without AM or PM is the sooner.
    public static func windowSooner(_ a: ClockTime, _ b: ClockTime, now: Date, calendar: Calendar) -> ClockTime {
        windowTarget(a, now: now, calendar: calendar) <= windowTarget(b, now: now, calendar: calendar) ? a : b
    }

    /// "Today, in 3 hr 42 min", "Tomorrow, in 16 hr 22 min"; spoken with the durations in full.
    func preview(target: Date, now: Date) -> Phrase {
        let countdown = countdown(target.timeIntervalSince(now))
        return calendar.isDate(target, inSameDayAs: now) ? words.previewToday(countdown) : words.previewTomorrow(countdown)
    }

    /// "Today, in 3 hours, 42 minutes" / "Dzisiaj, za 3 godziny i 42 minuty": what VoiceOver says after the end time.
    public func spokenWindowPreview(target: Date, now: Date) -> String { preview(target: target, now: now).spoken }

    // MARK: The time window's dial

    /// Above the end time: "Today" or "Tomorrow" (a target is always one of them).
    public func dialDay(target: Date, now: Date) -> String {
        calendar.isDate(target, inSameDayAs: now) ? words.dialToday : words.dialTomorrow
    }

    /// `dialDay` as the dial shows it, in capitals: "TODAY", "JUTRO". Upper-cased in the language's own locale, not
    /// the region's (Polish words in a Turkish region get no dotted İ).
    public func dialDayCaption(target: Date, now: Date) -> String {
        dialDay(target: target, now: now).uppercased(with: words.durationLocale)
    }

    /// The end time alone, as the centre of the dial shows it: "18:50", "07:30", "6:50 PM".
    public func dialTime(_ target: Date) -> String { time(target) }

    /// Under the end time: "in 3 hr 42 min" / "za 3 godz. 42 min" (spoken "za 3 godziny i 42 minuty").
    func dialCountdownPhrase(target: Date, now: Date) -> Phrase {
        words.dialCountdown(countdown(target.timeIntervalSince(now)))
    }

    public func dialCountdown(target: Date, now: Date) -> String { dialCountdownPhrase(target: target, now: now).shown }

    /// The dial's VoiceOver value: the end time, then the spoken preview ("6:50 PM, Today, in 3 hours, 42 minutes").
    public func spokenDialValue(target: Date, now: Date) -> String {
        "\(time(target)), \(preview(target: target, now: now).spoken)"
    }

    /// The dial's tooltip and VoiceOver help.
    public var dialHelp: String { words.dialHelp }

    /// The dial's face in a 12-hour region: the locale's AM and PM symbols ("AM", "PM"); nil on a 24-hour clock.
    /// Read from the same "jmm" pattern as `time`, so the face is 12-hour exactly when the end time is.
    public var dialPeriods: (am: String, pm: String)? {
        guard let pattern = DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale),
              Self.patternLetters(pattern).contains(where: { "abB".contains($0) }) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        return (formatter.amSymbol, formatter.pmSymbol)
    }

    /// The numerals every three hours, noon and midnight left to the sun and the moon: 3, 6, 9, 15, 18, 21 on a
    /// 24-hour clock; 3, 6, 9 on both halves on a 12-hour one, with AM under the morning's 6 and PM under the
    /// evening's.
    public var dialNumerals: [DialNumeral] {
        let periods = dialPeriods
        return [180, 360, 540, 900, 1080, 1260].map { minute in
            let hour = minute / 60
            guard let periods else { return DialNumeral(minuteOfDay: minute, label: "\(hour)", period: nil) }
            let period = minute == 360 ? periods.am : minute == 1080 ? periods.pm : nil
            return DialNumeral(minuteOfDay: minute, label: "\(hour % 12 == 0 ? 12 : hour % 12)", period: period)
        }
    }

    /// A date pattern's field letters, without its quoted literals ("HH 'h' mm" has H and m).
    static func patternLetters(_ pattern: String) -> [Character] {
        var letters: [Character] = []
        var quoted = false
        for character in pattern {
            if character == "'" {
                quoted.toggle()
            } else if !quoted, character.isLetter {
                letters.append(character)
            }
        }
        return letters
    }

    // MARK: Alerts

    /// The alert after an explicit command, or nil when it worked (or when the link reports the problem:
    /// a helper of another version). Text: the refusal's sentence plus the remedy; the helper's own errors and a
    /// missing answer also offer the recovery guide.
    public func alert(_ kind: CommandKind, _ result: CommandRunner.Result) -> AlertContent? {
        let title = words.alertTitle(kind)
        guard case .reply(let reply) = result else {
            return AlertContent(title: title, text: "\(words.noAnswer) \(words.seeGuide)", offersGuide: true)
        }
        switch reply.outcome {
        case .ok, .protocolMismatch:
            return nil
        case .conflict:
            return AlertContent(title: title, text: words.conflict, offersGuide: false)
        case .refused:
            let (text, offersGuide) = refusal(reply.refusal)
            return AlertContent(title: title, text: text, offersGuide: offersGuide)
        }
    }

    /// A refusal's alert text, and whether the alert offers the recovery guide: the helper's own errors do; what
    /// blocks Stay Awake adds its remedy.
    func refusal(_ refusal: HelperReply.Refusal?) -> (text: String, offersGuide: Bool) {
        guard let refusal else { return (words.refusedWithoutReason, false) }
        switch refusal {
        case .limitTooShort(let minutes): return (words.limitTooShort(minutes: minutes), false)
        case .notInNormalMode: return (words.notInNormalMode, false)
        case .restoreFailed: return ("\(words.restoreFailed) \(words.seeGuide)", true)
        case .blocked(let blocker):
            switch blocker {
            case .unknown: return (words.refusedWithoutReason, false)
            case .cannotSaveState, .noFlagControl: return ("\(blockerSentence(blocker)) \(words.seeGuide)", true)
            case .foreignFlag, .batteryBelowEnable, .guardTrip:
                let text = [blockerSentence(blocker), blockerRemedy(blocker)].compactMap { $0 }.joined(separator: " ")
                return (text, false)
            }
        }
    }

    // MARK: Announcements (VoiceOver)

    /// What VoiceOver says after a command worked.
    public func announcement(_ kind: CommandKind, state: HelperState, now: Date) -> String {
        let end = state.deadline.map { spokenUntil($0, now: now) }
        switch kind {
        case .enable: return end.map(words.announceEnabled(until:)) ?? words.announceEnabledNoLimit
        case .changeLimit: return end.map(words.announceLimit(until:)) ?? words.announceNoLimit
        case .disable: return words.announceDisabled
        case .dismissNotice: return words.announceNoticeCleared
        case .restoreForeignFlag: return words.announceSleepRestored
        }
    }

    /// A new notice, the moment it arrives: "Stay Awake ended: battery at 19%."
    public func noticeAnnouncement(_ notice: HelperState.Notice) -> String {
        words.announceNotice(reason: noticeReason(notice))
    }

    /// A link problem once it shows (after the grace period): the header's title.
    public func linkAnnouncement(_ problem: LinkProblem) -> String { words.title(problem) + "." }

    /// Lines read as one text, each closed with a full stop.
    static func sentences(_ parts: [String]) -> String {
        parts.map { $0.hasSuffix(".") || $0.hasSuffix("…") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

// MARK: - The presentation rules of the helper's codes (the same whatever the wording)

extension GuardTrip {
    var cause: MenuText.Cause {
        switch self {
        case .batteryLow, .batteryTimeLow, .batteryCritical: .battery
        case .batteryHot: .batteryHeat
        case .overheated: .heat
        }
    }
}

extension HelperState.Notice {
    var cause: MenuText.Cause {
        switch self {
        case .guardTrip(let trip): trip.cause
        case .helperCrashed: .crash
        case .systemRestarted, .helperStopped, .appGone, .restoredByAnotherProgram, .unknown: .info
        }
    }

    /// An orange warning row; otherwise an info row.
    var isWarning: Bool { cause != .info }
}

extension HelperState.EnableBlocker {
    /// What a notice of the same cause waits for (its remedy); nil for a blocker no notice pairs with.
    var cause: MenuText.Cause? {
        switch self {
        case .batteryBelowEnable: .battery
        case .guardTrip(let trip): trip.cause
        case .cannotSaveState, .noFlagControl, .foreignFlag, .unknown: nil
        }
    }
}

/// An hour and a minute: the time window's value and its draft.
public struct ClockTime: Equatable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public init(_ date: Date, calendar: Calendar) {
        self.init(hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
    }

    /// From a minute of the day, wrapped into one day: 1440 is 00:00, −5 is 23:55.
    public init(minuteOfDay: Int) {
        let minute = (minuteOfDay % 1440 + 1440) % 1440
        self.init(hour: minute / 60, minute: minute % 60)
    }

    /// From text on a 24-hour clock: "23:30", "7:05".
    public init?(_ text: String) {
        guard let parts = text.wholeMatch(of: #/([0-9]{1,2}):([0-9]{2})/#), let hour = Int(parts.1), hour < 24,
              let minute = Int(parts.2), minute < 60 else { return nil }
        self.init(hour: hour, minute: minute)
    }

    /// Minutes since midnight: 0 for 00:00, 1439 for 23:59.
    public var minuteOfDay: Int { hour * 60 + minute }

    /// The next moment a clock shows this time, today or tomorrow. The minute it shows now counts too, although that
    /// began up to 60 s before `now`.
    func next(after now: Date, calendar: Calendar) -> Date {
        calendar.nextDate(after: now.addingTimeInterval(-60), matching: DateComponents(hour: hour, minute: minute),
                          matchingPolicy: .nextTime) ?? now
    }
}

/// A numeral on the dial's face: its place (minutes since midnight), its text and, on a 12-hour clock, the AM or
/// PM under it.
public struct DialNumeral: Equatable, Sendable {
    public let minuteOfDay: Int
    public let label: String
    public let period: String?

    public init(minuteOfDay: Int, label: String, period: String?) {
        self.minuteOfDay = minuteOfDay
        self.label = label
        self.period = period
    }
}

/// Which command an alert or an announcement is about.
public enum CommandKind: Equatable, Sendable, CaseIterable {
    /// setNoSleep while Stay Awake is off.
    case enable
    /// setNoSleep while Stay Awake is on.
    case changeLimit
    case disable
    case dismissNotice
    case restoreForeignFlag
}

public struct AlertContent: Equatable, Sendable {
    public let title: String
    public let text: String
    /// A second button, "Recovery Guide".
    public let offersGuide: Bool
}
