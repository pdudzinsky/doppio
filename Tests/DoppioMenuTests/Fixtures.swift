import DoppioCore
import Foundation
@testable import DoppioMenu

/// December 2026 in Warsaw; the 14th is a Monday. "Now" in the tests is 15:08.
enum Fixture {
    static let calendar = calendar("pl_PL")

    /// The Polish texts with today's formats (pl_PL): the Polish goldens.
    static let pl = text(.pl, "pl_PL")
    /// The English texts formatted for the United States (12-hour clock, "Mon, Dec 21").
    static let en = text(.en, "en_US")

    /// A language with a formatting locale, in Warsaw's time zone. The calendar's locale is the formatting locale,
    /// as Calendar.autoupdatingCurrent follows Locale.autoupdatingCurrent in the app.
    static func text(_ language: Language, _ locale: String) -> MenuText {
        MenuText(language, locale: Locale(identifier: locale), calendar: calendar(locale))
    }

    static func calendar(_ locale: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        calendar.locale = Locale(identifier: locale)
        return calendar
    }

    static func date(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    static let now = date(14, 15, 8)

    static func battery(_ percent: Int, tte: Int? = 300) -> PowerSnapshot {
        PowerSnapshot(onBattery: true, batteryPercent: percent, timeToEmptyMinutes: tte)
    }

    static let adapter = PowerSnapshot(onBattery: false, batteryPercent: 100)

    static func normal(_ power: PowerSnapshot = battery(82), notice: HelperState.Notice? = nil, foreignFlag: Bool = false,
                       flagControlOK: Bool = true, blocker: HelperState.EnableBlocker? = nil) -> HelperState {
        HelperState(mode: .normal, deadline: nil, baseVersion: 3, notice: notice, foreignFlag: foreignFlag,
                    flagControlOK: flagControlOK, enableBlocker: blocker, power: power)
    }

    static func noSleep(until deadline: Date? = nil, _ power: PowerSnapshot = battery(82),
                        flagControlOK: Bool = true) -> HelperState {
        HelperState(mode: .noSleep, deadline: deadline, baseVersion: 4, notice: nil, foreignFlag: false,
                    flagControlOK: flagControlOK, enableBlocker: nil, power: power)
    }

}

extension MenuText {
    /// The menu in this language and formats (`Fixture.pl.content(…)`, `Fixture.en.content(…)`).
    func content(_ state: HelperState?, link: LinkView = .ready, demo: Bool = false, unread: Bool = false,
                 noticeAt: Date? = nil, limitEndedAt: Date? = nil, busySince: Date? = nil,
                 awaitingReply: Bool = false, now: Date = Fixture.now) -> MenuContent {
        MenuContent.make(MenuInput(state: state, link: link, isDemo: demo, noticeUnread: unread, noticeAt: noticeAt,
                                   limitEndedAt: limitEndedAt, busySince: busySince, awaitingReply: awaitingReply,
                                   now: now, text: self))
    }
}

/// No-break spaces as plain ones, for readable expectations.
func plain(_ text: String?) -> String? {
    text?.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
}

func plain(_ lines: [String]) -> [String] { lines.map { plain($0)! } }

extension Header.Row {
    /// "symbol | title | detail" with plain spaces.
    var summary: String {
        [symbol, plain(title)!, plain(detail)].compactMap { $0 }.joined(separator: " | ")
    }
}

extension MenuItemContent {
    var visibleAndEnabled: Bool { !hidden && enabled }
}
