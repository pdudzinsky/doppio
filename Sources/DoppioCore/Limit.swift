import Foundation

/// Clock times, dates and durations for the status menu's texts (DoppioMenu's MenuText), in an injected
/// formatting locale and a calendar's time zone. The app passes Locale.autoupdatingCurrent, whose language already
/// follows the app's UI language and keeps the user's region and 12/24-hour setting (pl_PL, en_PL, en_US); tests
/// pass fixed locales.
public struct Formats: Sendable {
    public let locale: Locale
    public let calendar: Calendar

    public init(locale: Locale, calendar: Calendar) {
        self.locale = locale
        self.calendar = calendar
    }

    /// A clock time from the template "jmm": "18:50", or "6:50 PM" with U+202F before PM, so it never splits.
    public func time(_ date: Date) -> String {
        template("jmm", date)
    }

    /// `date` in a localized template: "EEEMMMd" is "Thu, Dec 17" in en_US and "Thu 17 Dec" in en_GB.
    public func template(_ template: String, _ date: Date) -> String {
        let formatter = formatter()
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    /// `date` in a fixed DateFormatter pattern: "EEE d MMM" is "czw. 17 gru" in pl_PL.
    public func pattern(_ pattern: String, _ date: Date) -> String {
        let formatter = formatter()
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    /// `date` falls on the day after `now`, in the calendar.
    public func isTomorrow(_ date: Date, _ now: Date) -> Bool {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return false }
        return calendar.isDate(date, inSameDayAs: tomorrow)
    }

    private func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        return formatter
    }

    /// Hours and minutes, rounded up to the minute: "3 godz. 42 min" (pl_PL), "3 hr 42 min" (en). The locale is a
    /// language's own (MenuText), not the formatting locale: en_GB would write "3 hrs 42 min".
    public static func countdown(_ seconds: TimeInterval, locale: Locale) -> String {
        Duration.seconds(max(0, seconds)).formatted(
            .units(allowed: [.hours, .minutes], width: .condensedAbbreviated, fractionalPart: .hide(rounded: .up))
                .locale(locale))
    }

    /// For VoiceOver: "3 godziny i 42 minuty" (pl_PL), "3 hours, 42 minutes" (en).
    public static func spokenCountdown(_ seconds: TimeInterval, locale: Locale) -> String {
        Duration.seconds(max(0, seconds)).formatted(
            .units(allowed: [.hours, .minutes], width: .wide, fractionalPart: .hide(rounded: .up))
                .locale(locale))
    }
}
