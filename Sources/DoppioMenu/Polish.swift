import DoppioCore
import Foundation

/// The Polish translation: pl_PL typography (NBSP before "%" and "min", „…” quotes). VoiceOver reads a header
/// text in `spoken(_:)`'s words, or in its own spoken form where a count changes the noun, and the status item
/// as it is shown.
struct Polish: Words {
    static let nbsp = "\u{00A0}"

    /// The Polish plural of a count (CLDR): one for 1; few for 2–4, 22–24, … but not 12–14; many otherwise.
    static func plural(_ n: Int, one: String, few: String, many: String) -> String {
        if n == 1 { return one }
        return (2...4).contains(n % 10) && !(12...14).contains(n % 100) ? few : many
    }

    /// "1 godzinę", "2 godziny", "5 godzin" (after "Przez", "na").
    private static func hours(_ n: Int) -> String {
        "\(n) \(plural(n, one: "godzinę", few: "godziny", many: "godzin"))"
    }

    /// "1 minuta", "2 minuty", "30 minut" (spoken, after "mniej niż").
    private static func minuteCount(_ n: Int) -> String {
        "\(n) \(plural(n, one: "minuta", few: "minuty", many: "minut"))"
    }

    /// The verb before a countdown agrees with its first number: "Została 1 godz.", "Zostały 3 godz. 42 min",
    /// "Zostało 5 godz." (godzina and minuta are both feminine; the countdown has no other units).
    private static func remains(_ countdown: Phrase) -> String {
        let first = Int(countdown.shown.prefix { $0.isASCII && $0.isNumber }) ?? 0
        return plural(first, one: "Została", few: "Zostały", many: "Zostało")
    }

    /// A spoken countdown after "za" (accusative): Foundation's "1 godzina", "1 minuta" become "1 godzinę",
    /// "1 minutę"; every other count reads the same in both cases.
    private static func accusative(_ countdown: String) -> String {
        countdown.replacingOccurrences(of: "godzina", with: "godzinę").replacingOccurrences(of: "minuta", with: "minutę")
    }

    /// Said as `spoken(_:)` makes it.
    private func said(_ text: String) -> Phrase { Phrase(text, spoken: spoken(text)) }

    // MARK: Numbers, durations and spoken forms

    func percent(_ value: Int) -> String { "\(value)\(Self.nbsp)%" }
    var durationLocale: Locale { Locale(identifier: "pl_PL") }

    /// "%" in full, "·" as a comma. A count whose noun changes with the number has a spoken form of its own.
    func spoken(_ shown: String) -> String {
        shown.replacingOccurrences(of: "\(Self.nbsp)%", with: " procent")
            .replacingOccurrences(of: " · ", with: ", ")
            .replacingOccurrences(of: Self.nbsp, with: " ")
    }

    // MARK: Status item

    func statusDescription(_ status: String, demo: Bool) -> String { "\(demo ? "Doppio (demo)" : "Doppio") – \(status)" }
    var statusOff: String { "tryb normalny" }
    var statusOnNoLimit: Phrase { Phrase("bez uśpienia, bez limitu") }
    func statusOnUntil(_ until: Phrase) -> Phrase { Phrase("bez uśpienia \(until.shown)") }
    func statusEndedAt(_ time: String, reason: Phrase) -> Phrase { Phrase("tryb bez uśpienia zakończony o \(time) (\(reason.shown))") }
    func statusEnded(reason: Phrase) -> Phrase { Phrase("tryb bez uśpienia zakończony (\(reason.shown))") }
    var statusConnecting: String { "łączenie z pomocnikiem" }
    var statusForeignFlag: String { "uśpienie wyłączył inny program" }
    var statusNoControl: String { "brak kontroli nad uśpieniem" }
    var statusSaveError: String { "pomocnik nie może zapisać stanu" }

    func status(_ problem: LinkProblem) -> String {
        switch problem {
        case .notRunning: "pomocnik nie działa"
        case .notResponding: "pomocnik nie odpowiada"
        case .otherVersion: "pomocnik ma inną wersję"
        case .unreadable: "pomocnik odpowiada błędnie"
        }
    }

    // MARK: Menu items

    var start: String { "Włącz tryb bez uśpienia" }
    var stop: String { "Wyłącz tryb bez uśpienia" }
    var startWithLimit: String { "Włącz z limitem" }
    var changeLimit: String { "Zmień limit" }
    var restoreSleep: String { "Przywróć uśpienie" }
    var copyCommand: String { "Kopiuj polecenie awaryjne" }
    var hideNotice: String { "Usuń komunikat" }
    var recoveryGuide: String { "Instrukcja awaryjna" }
    var quit: String { "Zakończ Doppio" }
    var quitEndsMode: String { "Wyłączy tryb bez uśpienia" }
    var extend: String { "Przedłuż o godzinę" }
    var noLimit: String { "Bez limitu" }
    var customTime: String { "Do wybranej godziny…" }
    func preset(hours: Int) -> String { "Przez \(Self.hours(hours))" }
    func startLabel(hours: Int, until: String) -> String { "Włącz na \(Self.hours(hours)), \(until)" }
    func changeLabel(hours: Int, until: String) -> String { "Zmień limit na \(Self.hours(hours)), \(until)" }
    func extendLabel(until: String) -> String { "\(extend), \(until)" }

    // MARK: Ends: "do 18:50", "do jutra, 07:30", "do czw. 17 gru, 09:05"; spoken "do czwartku, 17 grudnia, 09:05"

    func untilToday(_ time: String) -> String { "do \(time)" }
    func untilTomorrow(_ time: String) -> String { "do jutra, \(time)" }
    func untilLater(_ end: Date, time: String, _ formats: Formats) -> String {
        "do \(formats.pattern("EEE d MMM", end)), \(time)"
    }
    func spokenUntilLater(_ end: Date, time: String, _ formats: Formats) -> String {
        let weekday = Self.untilWeekday[formats.calendar.component(.weekday, from: end) - 1]
        return "do \(weekday), \(formats.pattern("d MMMM", end)), \(time)"
    }

    /// Calendar weekday 1 = Sunday, after "do".
    static let untilWeekday = ["niedzieli", "poniedziałku", "wtorku", "środy", "czwartku", "piątku", "soboty"]

    // MARK: Header: titles and lines

    var connectingTitle: String { "Łączenie z pomocnikiem…" }
    var normalTitle: String { "Tryb normalny" }
    var foreignTitle: String { "Uśpienie wyłączył inny program" }
    var noLimitTitle: Phrase { said("Bez uśpienia, bez limitu") }
    func untilTitle(_ until: Phrase) -> Phrase { Phrase("Bez uśpienia \(until.shown)", spoken: "Bez uśpienia \(until.spoken)") }

    func title(_ problem: LinkProblem) -> String {
        switch problem {
        case .notRunning: "Pomocnik Doppio nie działa"
        case .notResponding: "Pomocnik Doppio nie odpowiada"
        case .otherVersion: "Pomocnik Doppio ma inną wersję"
        case .unreadable: "Pomocnik Doppio odpowiada błędnie"
        }
    }

    var lidSleeps: String { "Mac zaśnie po zamknięciu klapy." }
    var lidAwake: String { "Mac nie zaśnie po zamknięciu klapy." }
    var lidUnknown: String { "Nie wiadomo, czy Mac zaśnie." }
    var lidUnknownYet: String { "Nie wiadomo jeszcze, czy Mac zaśnie." }
    var pointToGuide: String { "Wybierz „Instrukcja awaryjna”." }
    var reinstall: String { "Zainstaluj Doppio ponownie." }
    func timeLeft(_ countdown: Phrase) -> Phrase {
        let verb = Self.remains(countdown)
        return Phrase("\(verb) \(countdown.shown)", spoken: "\(verb) \(countdown.spoken)")
    }

    // MARK: Header: rows

    var reconnecting: String { "Ponowne łączenie…" }
    var waitingForAnswer: String { "Oczekiwanie na odpowiedź…" }
    var waitingForHelper: String { "Oczekiwanie na pomocnika…" }
    var demo: String { "Tryb demonstracyjny: ustawienia Maca bez zmian." }
    var noControlTitle: String { "Doppio nie ma kontroli nad uśpieniem" }
    var noControlDetail: String { "Uśpienie może pozostać wyłączone. Użyj polecenia awaryjnego." }
    var heatTitle: String { "Mac się nagrzewa" }
    var heatDetail: String { "Przy dalszym wzroście temperatury tryb bez uśpienia się zakończy." }
    func guardLine(minPercent: Int) -> String { "Tryb bez uśpienia kończy się poniżej \(percent(minPercent))." }
    func battery(_ percent: Int) -> String { "Bateria \(self.percent(percent))" }
    func adapter(_ percent: Int) -> Phrase { said("Zasilacz · bateria \(self.percent(percent))") }
    func batteryEndsModeAt(_ time: String) -> String { "Tryb bez uśpienia kończy się około \(time)" }
    var batteryEndsModeSoon: String { "Tryb bez uśpienia wkrótce się kończy" }
    func plugIn(_ percent: Int) -> String { "Bateria \(self.percent(percent)). Podłącz zasilacz." }
    func limitEnded(_ time: String) -> String { "Limit minął o \(time)" }
    func noticeRowAt(_ time: String, reason: Phrase) -> Phrase {
        Phrase("Zakończono o \(time): \(reason.shown)", spoken: "Zakończono o \(time): \(reason.spoken)")
    }
    func noticeRow(reason: Phrase) -> Phrase { Phrase("Zakończono: \(reason.shown)", spoken: "Zakończono: \(reason.spoken)") }
    var noticeRemedyBattery: String { "Podłącz zasilacz, aby włączyć ponownie." }
    var noticeRemedyHeat: String { "Poczekaj, aż Mac ostygnie, aby włączyć ponownie." }
    var noticeRemedyBatteryHeat: String { "Poczekaj, aż bateria ostygnie, aby włączyć ponownie." }

    // MARK: What ended "Bez uśpienia"

    func reasonBatteryAt(_ percent: Int) -> String { "bateria \(self.percent(percent))" }
    func reasonLowTime(minutes: Int) -> Phrase {
        Phrase("zostało mniej niż \(minutes)\(Self.nbsp)min baterii",
               spoken: "zostało mniej niż \(Self.minuteCount(minutes)) baterii")
    }
    var reasonBatteryCritical: String { "krytyczny poziom baterii" }
    var reasonBatteryTooHot: String { "bateria za gorąca" }
    var reasonMacTooHot: String { "Mac za gorący" }
    var reasonHelperCrashed: String { "awaria pomocnika" }
    var reasonRestarted: String { "restart systemu" }
    var reasonHelperStopped: String { "pomocnik zatrzymany" }
    var reasonAppGone: String { "Doppio nie działało" }
    var reasonRestoredByAnotherApp: String { "uśpienie przywrócił inny program" }
    var reasonUnknown: String { "nieznana przyczyna" }

    // MARK: What blocks "Bez uśpienia"

    func blockerLowBattery(_ percent: Int, needs required: Int) -> String {
        "Bateria \(self.percent(percent)): włączenie wymaga \(self.percent(required))"
    }
    var blockerMacTooHot: String { "Mac jest za gorący" }
    var blockerBatteryTooHot: String { "Bateria jest za gorąca" }
    var blockerBatteryCritical: String { "Poziom baterii jest krytyczny" }
    func blockerLowTime(minutes: Int) -> Phrase {
        Phrase("Zostało mniej niż \(minutes)\(Self.nbsp)min baterii",
               spoken: "Zostało mniej niż \(Self.minuteCount(minutes)) baterii")
    }
    var blockerSaveError: String { "Pomocnik Doppio nie może zapisać stanu" }
    var blockerNoControl: String { "Doppio nie ma kontroli nad uśpieniem" }
    var blockerUnavailable: String { "Tryb bez uśpienia jest niedostępny" }
    func sentenceLowBattery(_ percent: Int, needs required: Int) -> String {
        "Bateria \(self.percent(percent)): włączenie wymaga \(self.percent(required))."
    }
    func sentenceUnavailable(reason: String) -> String { "Tryb bez uśpienia jest niedostępny: \(reason)." }
    var sentenceForeignFlag: String { "Uśpienie wyłączył inny program." }
    var sentenceSaveError: String { "Pomocnik Doppio nie może zapisać stanu." }
    var sentenceNoControl: String { "Doppio nie ma kontroli nad uśpieniem." }
    var remedyPlugInOrCharge: String { "Podłącz zasilacz albo naładuj baterię." }
    var remedyWaitToCool: String { "Poczekaj, aż ostygnie." }
    var remedyPlugIn: String { "Podłącz zasilacz." }
    var remedyMacCool: String { "Poczekaj, aż Mac ostygnie." }
    var remedyBatteryCool: String { "Poczekaj, aż bateria ostygnie." }
    var remedyChooseRestoreSleep: String { "Wybierz „Przywróć uśpienie”." }

    // MARK: The time window

    var commitStart: String { "Włącz" }
    var commitChange: String { "Zmień" }
    var limitWindowFieldLabel: String { "Do godziny" }
    var cancel: String { "Anuluj" }
    func currentUntil(_ until: String) -> String { "Obecnie \(until)" }
    var currentNoLimit: String { "Obecnie bez limitu" }
    func previewToday(_ countdown: Phrase) -> Phrase {
        Phrase("Dzisiaj, za \(countdown.shown)", spoken: "Dzisiaj, za \(Self.accusative(countdown.spoken))")
    }
    func previewTomorrow(_ countdown: Phrase) -> Phrase {
        Phrase("Jutro, za \(countdown.shown)", spoken: "Jutro, za \(Self.accusative(countdown.spoken))")
    }
    var dialToday: String { "Dzisiaj" }
    var dialTomorrow: String { "Jutro" }
    func dialCountdown(_ countdown: Phrase) -> Phrase {
        Phrase("za \(countdown.shown)", spoken: "za \(Self.accusative(countdown.spoken))")
    }
    var dialHelp: String {
        "Przeciągnij uchwyt, przewiń albo wpisz godzinę. Strzałki zmieniają czas o 5\(Self.nbsp)minut, a z klawiszem Shift – o godzinę."
    }

    // MARK: The recovery window

    func guideMissing(command: String) -> String {
        "Brak instrukcji w pakiecie aplikacji. Aby przywrócić uśpienie, uruchom w Terminalu polecenie: \(command)"
    }
    var otherSituations: String { "Inne sytuacje" }
    var openTerminal: String { "Otwórz Terminal" }
    var copied: String { "Skopiowano" }
    func copyCommandLabel(_ command: String) -> String { "Kopiuj polecenie: \(command)" }

    // MARK: The hidden main menu

    var fileMenu: String { "Plik" }
    var editMenu: String { "Edycja" }
    var close: String { "Zamknij" }
    var copy: String { "Kopiuj" }
    var selectAll: String { "Zaznacz wszystko" }

    // MARK: Alerts

    var ok: String { "OK" }
    var seeGuide: String { "Wybierz „Instrukcja awaryjna”." }
    var noAnswer: String { "Pomocnik Doppio nie odpowiada." }
    var conflict: String { "Stan zmienił się w tej samej chwili. Wybierz jeszcze raz." }
    var refusedWithoutReason: String { "Pomocnik Doppio odmówił." }
    var notInNormalMode: String { "Najpierw wróć do trybu normalnego." }
    var restoreFailed: String { "Uśpienie może być nadal wyłączone." }
    func limitTooShort(minutes: Int) -> String {
        "Ustaw co najmniej \(minutes) \(Self.plural(minutes, one: "minutę", few: "minuty", many: "minut"))."
    }

    func alertTitle(_ kind: CommandKind) -> String {
        switch kind {
        case .enable: "Nie można włączyć trybu bez uśpienia"
        case .changeLimit: "Nie można zmienić limitu"
        case .disable: "Nie można wyłączyć trybu bez uśpienia"
        case .dismissNotice: "Nie można usunąć komunikatu"
        case .restoreForeignFlag: "Nie można przywrócić uśpienia"
        }
    }

    // MARK: Announcements

    func announceEnabled(until: String) -> String { "Tryb bez uśpienia włączony \(until)." }
    var announceEnabledNoLimit: String { "Tryb bez uśpienia włączony, bez limitu." }
    func announceLimit(until: String) -> String { "Limit: \(until)." }
    var announceNoLimit: String { "Bez limitu." }
    var announceDisabled: String { "Tryb bez uśpienia wyłączony." }
    var announceNoticeCleared: String { "Komunikat usunięty." }
    var announceSleepRestored: String { "Uśpienie przywrócone." }
    var announceCopied: String { "Skopiowano polecenie awaryjne." }
    var announceCommandCopied: String { "Skopiowano polecenie." }
    func announceNotice(reason: Phrase) -> String { "Tryb bez uśpienia zakończony: \(reason.spoken)." }
}
