import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// Every text of one language's table with sample values, in the order of the Words protocol. A key is the
/// requirement's name, then ":variant" for another sample, or ".spoken" for a Phrase's VoiceOver form.
struct Catalog {
    private(set) var entries: [(key: String, text: String)] = []

    static let problems: [LinkProblem] = [.notRunning, .notResponding, .otherVersion, .unreadable]

    init(_ text: MenuText) {
        let words = text.words
        let formats = text.formats
        let time = text.time(Fixture.date(14, 18, 50))
        let later = Fixture.date(17, 9, 5)
        let laterTime = text.time(later)
        let reason = text.said(words.reasonBatteryAt(19))
        let until = text.end(Fixture.date(14, 18, 50), now: Fixture.now)
        let countdown = text.countdown(13_320)
        let spokenUntil = text.spokenUntil(Fixture.date(14, 18, 50), now: Fixture.now)

        add("percent", words.percent(82))
        add("durationLocale", words.durationLocale.identifier)
        add("spoken", words.spoken(words.adapter(100).shown))

        add("statusDescription", words.statusDescription(words.statusOff, demo: false))
        add("statusDescription:demo", words.statusDescription(words.statusOff, demo: true))
        add("statusOff", words.statusOff)
        add("statusOnNoLimit", words.statusOnNoLimit)
        add("statusOnUntil", words.statusOnUntil(until))
        add("statusEndedAt", words.statusEndedAt(time, reason: reason))
        add("statusEnded", words.statusEnded(reason: reason))
        add("statusConnecting", words.statusConnecting)
        add("statusForeignFlag", words.statusForeignFlag)
        add("statusNoControl", words.statusNoControl)
        add("statusSaveError", words.statusSaveError)
        for problem in Self.problems { add("status:\(problem)", words.status(problem)) }

        add("start", words.start)
        add("stop", words.stop)
        add("startWithLimit", words.startWithLimit)
        add("changeLimit", words.changeLimit)
        add("restoreSleep", words.restoreSleep)
        add("copyCommand", words.copyCommand)
        add("hideNotice", words.hideNotice)
        add("recoveryGuide", words.recoveryGuide)
        add("quit", words.quit)
        add("quitEndsMode", words.quitEndsMode)
        add("extend", words.extend)
        add("noLimit", words.noLimit)
        add("customTime", words.customTime)
        for hours in [1, 2, 4] { add("preset:\(hours)", words.preset(hours: hours)) }
        for hours in [1, 2] { add("startLabel:\(hours)", words.startLabel(hours: hours, until: spokenUntil)) }
        for hours in [1, 2] { add("changeLabel:\(hours)", words.changeLabel(hours: hours, until: spokenUntil)) }
        add("extendLabel", words.extendLabel(until: spokenUntil))

        add("untilToday", words.untilToday(time))
        add("untilTomorrow", words.untilTomorrow(laterTime))
        add("untilLater", words.untilLater(later, time: laterTime, formats))
        add("spokenUntilLater", words.spokenUntilLater(later, time: laterTime, formats))

        add("connectingTitle", words.connectingTitle)
        add("normalTitle", words.normalTitle)
        add("foreignTitle", words.foreignTitle)
        add("noLimitTitle", words.noLimitTitle)
        add("untilTitle", words.untilTitle(until))
        for problem in Self.problems { add("title:\(problem)", words.title(problem)) }
        add("lidSleeps", words.lidSleeps)
        add("lidAwake", words.lidAwake)
        add("lidUnknown", words.lidUnknown)
        add("lidUnknownYet", words.lidUnknownYet)
        add("pointToGuide", words.pointToGuide)
        add("reinstall", words.reinstall)
        add("timeLeft", words.timeLeft(countdown))

        add("reconnecting", words.reconnecting)
        add("waitingForAnswer", words.waitingForAnswer)
        add("waitingForHelper", words.waitingForHelper)
        add("demo", words.demo)
        add("noControlTitle", words.noControlTitle)
        add("noControlDetail", words.noControlDetail)
        add("heatTitle", words.heatTitle)
        add("heatDetail", words.heatDetail)
        add("guardLine", words.guardLine(minPercent: 20))
        add("battery", words.battery(82))
        add("adapter", words.adapter(100))
        add("batteryEndsModeAt", words.batteryEndsModeAt(text.time(Fixture.date(14, 16, 40))))
        add("batteryEndsModeSoon", words.batteryEndsModeSoon)
        add("plugIn", words.plugIn(45))
        add("limitEnded", words.limitEnded(text.time(Fixture.date(14, 14, 50))))
        add("noticeRowAt", words.noticeRowAt(text.time(Fixture.date(14, 14, 31)), reason: reason))
        add("noticeRow", words.noticeRow(reason: reason))
        add("noticeRemedyBattery", words.noticeRemedyBattery)
        add("noticeRemedyHeat", words.noticeRemedyHeat)
        add("noticeRemedyBatteryHeat", words.noticeRemedyBatteryHeat)

        add("reasonBatteryAt", words.reasonBatteryAt(19))
        for minutes in [1, 30] { add("reasonLowTime:\(minutes)", words.reasonLowTime(minutes: minutes)) }
        add("reasonBatteryCritical", words.reasonBatteryCritical)
        add("reasonBatteryTooHot", words.reasonBatteryTooHot)
        add("reasonMacTooHot", words.reasonMacTooHot)
        add("reasonHelperCrashed", words.reasonHelperCrashed)
        add("reasonRestarted", words.reasonRestarted)
        add("reasonHelperStopped", words.reasonHelperStopped)
        add("reasonAppGone", words.reasonAppGone)
        add("reasonRestoredByAnotherApp", words.reasonRestoredByAnotherApp)
        add("reasonUnknown", words.reasonUnknown)

        add("blockerLowBattery", words.blockerLowBattery(22, needs: 25))
        add("blockerMacTooHot", words.blockerMacTooHot)
        add("blockerBatteryTooHot", words.blockerBatteryTooHot)
        add("blockerBatteryCritical", words.blockerBatteryCritical)
        for minutes in [1, 30] { add("blockerLowTime:\(minutes)", words.blockerLowTime(minutes: minutes)) }
        add("blockerSaveError", words.blockerSaveError)
        add("blockerNoControl", words.blockerNoControl)
        add("blockerUnavailable", words.blockerUnavailable)
        add("sentenceLowBattery", words.sentenceLowBattery(22, needs: 25))
        add("sentenceUnavailable", words.sentenceUnavailable(reason: words.reasonMacTooHot))
        add("sentenceForeignFlag", words.sentenceForeignFlag)
        add("sentenceSaveError", words.sentenceSaveError)
        add("sentenceNoControl", words.sentenceNoControl)
        add("remedyPlugInOrCharge", words.remedyPlugInOrCharge)
        add("remedyWaitToCool", words.remedyWaitToCool)
        add("remedyPlugIn", words.remedyPlugIn)
        add("remedyMacCool", words.remedyMacCool)
        add("remedyBatteryCool", words.remedyBatteryCool)
        add("remedyChooseRestoreSleep", words.remedyChooseRestoreSleep)

        add("commitStart", words.commitStart)
        add("commitChange", words.commitChange)
        add("limitWindowFieldLabel", words.limitWindowFieldLabel)
        add("cancel", words.cancel)
        add("currentUntil", words.currentUntil(until.shown))
        add("currentNoLimit", words.currentNoLimit)
        add("previewToday", words.previewToday(countdown))
        add("previewTomorrow", words.previewTomorrow(text.countdown(58_920)))
        add("dialToday", words.dialToday)
        add("dialTomorrow", words.dialTomorrow)
        add("dialCountdown", words.dialCountdown(countdown))
        add("dialHelp", words.dialHelp)

        add("guideMissing", words.guideMissing(command: MenuText.recoveryCommand))
        add("otherSituations", words.otherSituations)
        add("openTerminal", words.openTerminal)
        add("copied", words.copied)
        add("copyCommandLabel", words.copyCommandLabel(MenuText.recoveryCommand))

        add("fileMenu", words.fileMenu)
        add("editMenu", words.editMenu)
        add("close", words.close)
        add("copy", words.copy)
        add("selectAll", words.selectAll)

        add("ok", words.ok)
        add("seeGuide", words.seeGuide)
        add("noAnswer", words.noAnswer)
        add("conflict", words.conflict)
        add("refusedWithoutReason", words.refusedWithoutReason)
        add("notInNormalMode", words.notInNormalMode)
        add("restoreFailed", words.restoreFailed)
        for minutes in [1, 5] { add("limitTooShort:\(minutes)", words.limitTooShort(minutes: minutes)) }
        for kind in CommandKind.allCases { add("alertTitle:\(kind)", words.alertTitle(kind)) }

        add("announceEnabled", words.announceEnabled(until: spokenUntil))
        add("announceEnabledNoLimit", words.announceEnabledNoLimit)
        add("announceLimit", words.announceLimit(until: spokenUntil))
        add("announceNoLimit", words.announceNoLimit)
        add("announceDisabled", words.announceDisabled)
        add("announceNoticeCleared", words.announceNoticeCleared)
        add("announceSleepRestored", words.announceSleepRestored)
        add("announceCopied", words.announceCopied)
        add("announceCommandCopied", words.announceCommandCopied)
        add("announceNotice", words.announceNotice(reason: reason))
    }

    private mutating func add(_ key: String, _ text: String) { entries.append((key, text)) }

    private mutating func add(_ key: String, _ phrase: Phrase) {
        add(key, phrase.shown)
        add(key + ".spoken", phrase.spoken)
    }

    /// The requirement a key belongs to.
    static func requirement(_ key: String) -> String {
        String(key.prefix { $0 != ":" && $0 != "." })
    }

    /// The names of the Words protocol's requirements, read from its source.
    static func requirements() throws -> Set<String> {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/DoppioMenu/Language.swift")
        let text = try String(contentsOf: source, encoding: .utf8)
        let body = try #require(text.components(separatedBy: "protocol Words: Sendable {").last)
        var names = Set<String>()
        for line in body.split(separator: "\n") {
            let tokens = line.split(separator: " ")
            guard tokens.count > 1, tokens[0] == "func" || tokens[0] == "var" else { continue }
            names.insert(String(tokens[1].prefix { $0.isLetter || $0.isNumber || $0 == "_" }))
        }
        return names
    }
}

/// Both tables: complete, without placeholders, each in its own language.
@Suite struct TableTests {
    static let texts: [(Language, MenuText)] = [(.en, Fixture.en), (.pl, Fixture.pl)]

    /// Every requirement of Words has a sample here, so the checks below see every text.
    @Test func theCatalogCoversEveryRequirement() throws {
        let covered = Set(Catalog(Fixture.en).entries.map { Catalog.requirement($0.key) })
        let required = try Catalog.requirements()
        // The parse found the protocol (139 requirements today).
        #expect(required.count > 100)
        #expect(required.subtracting(covered).isEmpty, "not in the catalog: \(required.subtracting(covered).sorted())")
        #expect(covered.subtracting(required).isEmpty, "not in Words: \(covered.subtracting(required).sorted())")
    }

    @Test(arguments: texts)
    func everyKeyIsWorded(_ language: Language, _ text: MenuText) {
        let entries = Catalog(text).entries
        #expect(entries.count == Catalog(Fixture.pl).entries.count)
        for (key, text) in entries {
            #expect(!text.isEmpty, "\(language) \(key)")
            for leftover in ["{", "}", "%@", "\\(", "TODO", "  "] {
                #expect(!text.contains(leftover), "\(language) \(key): \(text)")
            }
            #expect(text == text.trimmingCharacters(in: .whitespacesAndNewlines), "\(language) \(key): \(text)")
        }
    }

    @Test func englishHasNoPolish() {
        let polish = CharacterSet(charactersIn: "ąćęłńóśźżĄĆĘŁŃÓŚŹŻ„")
        for (key, text) in Catalog(Fixture.en).entries {
            #expect(text.rangeOfCharacter(from: polish) == nil, "\(key): \(text)")
            for word in ["tryb", "bateria", "godz", "pomocnik", "limit:"] {
                #expect(!text.lowercased().contains(word), "\(key): \(text)")
            }
        }
    }

    @Test func polishHasNoEnglish() {
        for (key, text) in Catalog(Fixture.pl).entries {
            for word in ["Stay Awake", "Turn ", " the ", "Battery", "Recovery", "hr ", "’"] {
                #expect(!text.contains(word), "\(key): \(text)")
            }
        }
    }

    /// Today's Polish, word for word.
    @Test func polishIsTodaysText() {
        let entries = Catalog(Fixture.pl).entries
        #expect(entries.map(\.key) == Self.polish.map(\.0))
        for ((key, text), (_, expected)) in zip(entries, Self.polish) {
            #expect(text == expected, "\(key)")
        }
    }

    static let polish: [(String, String)] = [
        ("percent", "82\u{00A0}%"),
        ("durationLocale", "pl_PL"),
        ("spoken", "Zasilacz, bateria 100 procent"),
        ("statusDescription", "Doppio – tryb normalny"),
        ("statusDescription:demo", "Doppio (demo) – tryb normalny"),
        ("statusOff", "tryb normalny"),
        ("statusOnNoLimit", "bez uśpienia, bez limitu"),
        ("statusOnNoLimit.spoken", "bez uśpienia, bez limitu"),
        ("statusOnUntil", "bez uśpienia do 18:50"),
        ("statusOnUntil.spoken", "bez uśpienia do 18:50"),
        ("statusEndedAt", "tryb bez uśpienia zakończony o 18:50 (bateria 19\u{00A0}%)"),
        ("statusEndedAt.spoken", "tryb bez uśpienia zakończony o 18:50 (bateria 19\u{00A0}%)"),
        ("statusEnded", "tryb bez uśpienia zakończony (bateria 19\u{00A0}%)"),
        ("statusEnded.spoken", "tryb bez uśpienia zakończony (bateria 19\u{00A0}%)"),
        ("statusConnecting", "łączenie z pomocnikiem"),
        ("statusForeignFlag", "uśpienie wyłączył inny program"),
        ("statusNoControl", "brak kontroli nad uśpieniem"),
        ("statusSaveError", "pomocnik nie może zapisać stanu"),
        ("status:notRunning", "pomocnik nie działa"),
        ("status:notResponding", "pomocnik nie odpowiada"),
        ("status:otherVersion", "pomocnik ma inną wersję"),
        ("status:unreadable", "pomocnik odpowiada błędnie"),
        ("start", "Włącz tryb bez uśpienia"),
        ("stop", "Wyłącz tryb bez uśpienia"),
        ("startWithLimit", "Włącz z limitem"),
        ("changeLimit", "Zmień limit"),
        ("restoreSleep", "Przywróć uśpienie"),
        ("copyCommand", "Kopiuj polecenie awaryjne"),
        ("hideNotice", "Usuń komunikat"),
        ("recoveryGuide", "Instrukcja awaryjna"),
        ("quit", "Zakończ Doppio"),
        ("quitEndsMode", "Wyłączy tryb bez uśpienia"),
        ("extend", "Przedłuż o godzinę"),
        ("noLimit", "Bez limitu"),
        ("customTime", "Do wybranej godziny…"),
        ("preset:1", "Przez 1 godzinę"),
        ("preset:2", "Przez 2 godziny"),
        ("preset:4", "Przez 4 godziny"),
        ("startLabel:1", "Włącz na 1 godzinę, do 18:50"),
        ("startLabel:2", "Włącz na 2 godziny, do 18:50"),
        ("changeLabel:1", "Zmień limit na 1 godzinę, do 18:50"),
        ("changeLabel:2", "Zmień limit na 2 godziny, do 18:50"),
        ("extendLabel", "Przedłuż o godzinę, do 18:50"),
        ("untilToday", "do 18:50"),
        ("untilTomorrow", "do jutra, 09:05"),
        ("untilLater", "do czw. 17 gru, 09:05"),
        ("spokenUntilLater", "do czwartku, 17 grudnia, 09:05"),
        ("connectingTitle", "Łączenie z pomocnikiem…"),
        ("normalTitle", "Tryb normalny"),
        ("foreignTitle", "Uśpienie wyłączył inny program"),
        ("noLimitTitle", "Bez uśpienia, bez limitu"),
        ("noLimitTitle.spoken", "Bez uśpienia, bez limitu"),
        ("untilTitle", "Bez uśpienia do 18:50"),
        ("untilTitle.spoken", "Bez uśpienia do 18:50"),
        ("title:notRunning", "Pomocnik Doppio nie działa"),
        ("title:notResponding", "Pomocnik Doppio nie odpowiada"),
        ("title:otherVersion", "Pomocnik Doppio ma inną wersję"),
        ("title:unreadable", "Pomocnik Doppio odpowiada błędnie"),
        ("lidSleeps", "Mac zaśnie po zamknięciu klapy."),
        ("lidAwake", "Mac nie zaśnie po zamknięciu klapy."),
        ("lidUnknown", "Nie wiadomo, czy Mac zaśnie."),
        ("lidUnknownYet", "Nie wiadomo jeszcze, czy Mac zaśnie."),
        ("pointToGuide", "Wybierz „Instrukcja awaryjna”."),
        ("reinstall", "Zainstaluj Doppio ponownie."),
        ("timeLeft", "Zostały 3\u{00A0}godz.\u{00A0}42\u{00A0}min"),
        ("timeLeft.spoken", "Zostały 3 godziny i 42 minuty"),
        ("reconnecting", "Ponowne łączenie…"),
        ("waitingForAnswer", "Oczekiwanie na odpowiedź…"),
        ("waitingForHelper", "Oczekiwanie na pomocnika…"),
        ("demo", "Tryb demonstracyjny: ustawienia Maca bez zmian."),
        ("noControlTitle", "Doppio nie ma kontroli nad uśpieniem"),
        ("noControlDetail", "Uśpienie może pozostać wyłączone. Użyj polecenia awaryjnego."),
        ("heatTitle", "Mac się nagrzewa"),
        ("heatDetail", "Przy dalszym wzroście temperatury tryb bez uśpienia się zakończy."),
        ("guardLine", "Tryb bez uśpienia kończy się poniżej 20\u{00A0}%."),
        ("battery", "Bateria 82\u{00A0}%"),
        ("adapter", "Zasilacz · bateria 100\u{00A0}%"),
        ("adapter.spoken", "Zasilacz, bateria 100 procent"),
        ("batteryEndsModeAt", "Tryb bez uśpienia kończy się około 16:40"),
        ("batteryEndsModeSoon", "Tryb bez uśpienia wkrótce się kończy"),
        ("plugIn", "Bateria 45\u{00A0}%. Podłącz zasilacz."),
        ("limitEnded", "Limit minął o 14:50"),
        ("noticeRowAt", "Zakończono o 14:31: bateria 19\u{00A0}%"),
        ("noticeRowAt.spoken", "Zakończono o 14:31: bateria 19 procent"),
        ("noticeRow", "Zakończono: bateria 19\u{00A0}%"),
        ("noticeRow.spoken", "Zakończono: bateria 19 procent"),
        ("noticeRemedyBattery", "Podłącz zasilacz, aby włączyć ponownie."),
        ("noticeRemedyHeat", "Poczekaj, aż Mac ostygnie, aby włączyć ponownie."),
        ("noticeRemedyBatteryHeat", "Poczekaj, aż bateria ostygnie, aby włączyć ponownie."),
        ("reasonBatteryAt", "bateria 19\u{00A0}%"),
        ("reasonLowTime:1", "zostało mniej niż 1\u{00A0}min baterii"),
        ("reasonLowTime:1.spoken", "zostało mniej niż 1 minuta baterii"),
        ("reasonLowTime:30", "zostało mniej niż 30\u{00A0}min baterii"),
        ("reasonLowTime:30.spoken", "zostało mniej niż 30 minut baterii"),
        ("reasonBatteryCritical", "krytyczny poziom baterii"),
        ("reasonBatteryTooHot", "bateria za gorąca"),
        ("reasonMacTooHot", "Mac za gorący"),
        ("reasonHelperCrashed", "awaria pomocnika"),
        ("reasonRestarted", "restart systemu"),
        ("reasonHelperStopped", "pomocnik zatrzymany"),
        ("reasonAppGone", "Doppio nie działało"),
        ("reasonRestoredByAnotherApp", "uśpienie przywrócił inny program"),
        ("reasonUnknown", "nieznana przyczyna"),
        ("blockerLowBattery", "Bateria 22\u{00A0}%: włączenie wymaga 25\u{00A0}%"),
        ("blockerMacTooHot", "Mac jest za gorący"),
        ("blockerBatteryTooHot", "Bateria jest za gorąca"),
        ("blockerBatteryCritical", "Poziom baterii jest krytyczny"),
        ("blockerLowTime:1", "Zostało mniej niż 1\u{00A0}min baterii"),
        ("blockerLowTime:1.spoken", "Zostało mniej niż 1 minuta baterii"),
        ("blockerLowTime:30", "Zostało mniej niż 30\u{00A0}min baterii"),
        ("blockerLowTime:30.spoken", "Zostało mniej niż 30 minut baterii"),
        ("blockerSaveError", "Pomocnik Doppio nie może zapisać stanu"),
        ("blockerNoControl", "Doppio nie ma kontroli nad uśpieniem"),
        ("blockerUnavailable", "Tryb bez uśpienia jest niedostępny"),
        ("sentenceLowBattery", "Bateria 22\u{00A0}%: włączenie wymaga 25\u{00A0}%."),
        ("sentenceUnavailable", "Tryb bez uśpienia jest niedostępny: Mac za gorący."),
        ("sentenceForeignFlag", "Uśpienie wyłączył inny program."),
        ("sentenceSaveError", "Pomocnik Doppio nie może zapisać stanu."),
        ("sentenceNoControl", "Doppio nie ma kontroli nad uśpieniem."),
        ("remedyPlugInOrCharge", "Podłącz zasilacz albo naładuj baterię."),
        ("remedyWaitToCool", "Poczekaj, aż ostygnie."),
        ("remedyPlugIn", "Podłącz zasilacz."),
        ("remedyMacCool", "Poczekaj, aż Mac ostygnie."),
        ("remedyBatteryCool", "Poczekaj, aż bateria ostygnie."),
        ("remedyChooseRestoreSleep", "Wybierz „Przywróć uśpienie”."),
        ("commitStart", "Włącz"),
        ("commitChange", "Zmień"),
        ("limitWindowFieldLabel", "Do godziny"),
        ("cancel", "Anuluj"),
        ("currentUntil", "Obecnie do 18:50"),
        ("currentNoLimit", "Obecnie bez limitu"),
        ("previewToday", "Dzisiaj, za 3\u{00A0}godz.\u{00A0}42\u{00A0}min"),
        ("previewToday.spoken", "Dzisiaj, za 3 godziny i 42 minuty"),
        ("previewTomorrow", "Jutro, za 16\u{00A0}godz.\u{00A0}22\u{00A0}min"),
        ("previewTomorrow.spoken", "Jutro, za 16 godzin i 22 minuty"),
        ("dialToday", "Dzisiaj"),
        ("dialTomorrow", "Jutro"),
        ("dialCountdown", "za 3\u{00A0}godz.\u{00A0}42\u{00A0}min"),
        ("dialCountdown.spoken", "za 3 godziny i 42 minuty"),
        ("dialHelp", "Przeciągnij uchwyt, przewiń albo wpisz godzinę. Strzałki zmieniają czas o 5\u{00A0}minut, a z klawiszem Shift – o godzinę."),
        ("guideMissing", "Brak instrukcji w pakiecie aplikacji. Aby przywrócić uśpienie, uruchom w Terminalu polecenie: sudo pmset -a disablesleep 0"),
        ("otherSituations", "Inne sytuacje"),
        ("openTerminal", "Otwórz Terminal"),
        ("copied", "Skopiowano"),
        ("copyCommandLabel", "Kopiuj polecenie: sudo pmset -a disablesleep 0"),
        ("fileMenu", "Plik"),
        ("editMenu", "Edycja"),
        ("close", "Zamknij"),
        ("copy", "Kopiuj"),
        ("selectAll", "Zaznacz wszystko"),
        ("ok", "OK"),
        ("seeGuide", "Wybierz „Instrukcja awaryjna”."),
        ("noAnswer", "Pomocnik Doppio nie odpowiada."),
        ("conflict", "Stan zmienił się w tej samej chwili. Wybierz jeszcze raz."),
        ("refusedWithoutReason", "Pomocnik Doppio odmówił."),
        ("notInNormalMode", "Najpierw wróć do trybu normalnego."),
        ("restoreFailed", "Uśpienie może być nadal wyłączone."),
        ("limitTooShort:1", "Ustaw co najmniej 1 minutę."),
        ("limitTooShort:5", "Ustaw co najmniej 5 minut."),
        ("alertTitle:enable", "Nie można włączyć trybu bez uśpienia"),
        ("alertTitle:changeLimit", "Nie można zmienić limitu"),
        ("alertTitle:disable", "Nie można wyłączyć trybu bez uśpienia"),
        ("alertTitle:dismissNotice", "Nie można usunąć komunikatu"),
        ("alertTitle:restoreForeignFlag", "Nie można przywrócić uśpienia"),
        ("announceEnabled", "Tryb bez uśpienia włączony do 18:50."),
        ("announceEnabledNoLimit", "Tryb bez uśpienia włączony, bez limitu."),
        ("announceLimit", "Limit: do 18:50."),
        ("announceNoLimit", "Bez limitu."),
        ("announceDisabled", "Tryb bez uśpienia wyłączony."),
        ("announceNoticeCleared", "Komunikat usunięty."),
        ("announceSleepRestored", "Uśpienie przywrócone."),
        ("announceCopied", "Skopiowano polecenie awaryjne."),
        ("announceCommandCopied", "Skopiowano polecenie."),
        ("announceNotice", "Tryb bez uśpienia zakończony: bateria 19 procent."),
    ]
}

/// The language comes from the bundle's preferred localizations: Polish only for Polish, English otherwise.
@Suite struct LanguageChoiceTests {
    @Test(arguments: [(["pl"], Language.pl), (["pl-PL"], .pl), (["pl_PL"], .pl), (["en"], .en), (["en-GB"], .en),
                      (["de"], .en), (["de", "pl"], .en), (["fr-CA"], .en), ([], .en)])
    func language(_ example: ([String], Language)) {
        #expect(Language(preferredLocalizations: example.0) == example.1)
    }
}

@Suite struct PluralTests {
    @Test func english() {
        #expect(English.plural(1, one: "hour", other: "hours") == "hour")
        #expect(English.plural(2, one: "hour", other: "hours") == "hours")
        let words = English()
        #expect(words.preset(hours: 1) == "For 1 Hour")
        #expect(words.preset(hours: 2) == "For 2 Hours")
        #expect(words.limitTooShort(minutes: 1) == "Choose a time limit of at least 1 minute.")
        #expect(words.limitTooShort(minutes: 2) == "Choose a time limit of at least 2 minutes.")
        #expect(words.reasonLowTime(minutes: 1).spoken == "less than 1 minute of battery remaining")
        #expect(words.reasonLowTime(minutes: 2).spoken == "less than 2 minutes of battery remaining")
    }

    /// CLDR: one for 1; few for 2–4, 22–24, … but not 12–14; many otherwise.
    @Test(arguments: [(1, "minutę"), (2, "minuty"), (5, "minut"), (12, "minut"), (22, "minuty"), (25, "minut")])
    func polish(_ example: (Int, String)) {
        #expect(Polish.plural(example.0, one: "minutę", few: "minuty", many: "minut") == example.1)
        #expect(Polish().limitTooShort(minutes: example.0) == "Ustaw co najmniej \(example.0) \(example.1).")
    }

    @Test(arguments: [(1, "Przez 1 godzinę"), (2, "Przez 2 godziny"), (5, "Przez 5 godzin"), (12, "Przez 12 godzin"),
                      (22, "Przez 22 godziny"), (25, "Przez 25 godzin")])
    func polishHours(_ example: (Int, String)) {
        #expect(Polish().preset(hours: example.0) == example.1)
    }

    /// The low-time texts show "min" and say the minutes with the noun that agrees with the count.
    @Test(arguments: [(1, "1 minuta"), (2, "2 minuty"), (5, "5 minut"), (12, "12 minut"), (22, "22 minuty"),
                      (30, "30 minut")])
    func polishSpokenMinutes(_ example: (Int, String)) {
        let words = Polish()
        #expect(words.reasonLowTime(minutes: example.0)
                == Phrase("zostało mniej niż \(example.0)\u{00A0}min baterii", spoken: "zostało mniej niż \(example.1) baterii"))
        #expect(words.blockerLowTime(minutes: example.0)
                == Phrase("Zostało mniej niż \(example.0)\u{00A0}min baterii", spoken: "Zostało mniej niż \(example.1) baterii"))
    }
}

/// Clock times, dates and durations in the injected formatting locale.
@Suite struct LocaleFormatTests {
    typealias F = Fixture

    @Test func englishUnitedStates() {
        let text = F.text(.en, "en_US")
        #expect(text.until(F.date(14, 18, 50), now: F.now) == "until 6:50\u{202F}PM")
        #expect(text.until(F.date(15, 10, 48), now: F.now) == "until 10:48\u{202F}AM tomorrow")
        #expect(text.until(F.date(21, 9, 5), now: F.now) == "until Mon, Dec 21 at 9:05\u{202F}AM")
        #expect(text.spokenUntil(F.date(21, 9, 5), now: F.now) == "until Monday, December 21 at 9:05\u{202F}AM")
        #expect(text.countdown(13_320) == Phrase("3\u{00A0}hr\u{00A0}42\u{00A0}min", spoken: "3 hours, 42 minutes"))
        #expect(text.dialDay(target: F.date(15, 7, 30), now: F.now) == "Tomorrow")
        #expect(text.dialCountdown(target: F.date(15, 7, 30), now: F.now) == "in 16\u{00A0}hr\u{00A0}22\u{00A0}min")
        #expect(text.spokenWindowPreview(target: F.date(14, 18, 50), now: F.now) == "Today, in 3 hours, 42 minutes")
        #expect(text.currentLimit(F.date(14, 18, 50), now: F.now) == "Currently until 6:50\u{202F}PM")
        // The dial's centre and its VoiceOver value; a 12-hour face.
        #expect(text.dialTime(F.date(15, 7, 30)) == "7:30\u{202F}AM")
        #expect(text.spokenDialValue(target: F.date(14, 18, 50), now: F.now) == "6:50\u{202F}PM, Today, in 3 hours, 42 minutes")
        #expect(text.dialPeriods?.am == "AM" && text.dialPeriods?.pm == "PM")
    }

    @Test func englishBritain() {
        let text = F.text(.en, "en_GB")
        #expect(text.until(F.date(14, 18, 50), now: F.now) == "until 18:50")
        #expect(text.until(F.date(15, 7, 30), now: F.now) == "until 07:30 tomorrow")
        #expect(text.until(F.date(21, 9, 5), now: F.now) == "until Mon 21 Dec at 09:05")
        #expect(text.spokenUntil(F.date(21, 9, 5), now: F.now) == "until Monday, 21 December at 09:05")
        // The language's durations, not the region's ("3 hrs 42 min").
        #expect(text.countdown(13_320).shown == "3\u{00A0}hr\u{00A0}42\u{00A0}min")
        #expect(text.dialCountdown(target: F.date(14, 18, 50), now: F.now) == "in 3\u{00A0}hr\u{00A0}42\u{00A0}min")
        // A 24-hour face.
        #expect(text.dialPeriods == nil)
    }

    /// English in Poland: what a Mac set to the region Poland gives an app in English.
    @Test func englishPoland() {
        let text = F.text(.en, "en_PL")
        #expect(text.until(F.date(14, 18, 50), now: F.now) == "until 18:50")
        #expect(text.until(F.date(21, 9, 5), now: F.now) == "until Mon, 21 Dec at 09:05")
        #expect(text.content(F.normal()).header.rows.map(\.title) == ["Battery 82%"])
    }

    @Test func polishPoland() {
        let text = F.text(.pl, "pl_PL")
        #expect(text.until(F.date(14, 18, 50), now: F.now) == "do 18:50")
        #expect(text.until(F.date(15, 7, 30), now: F.now) == "do jutra, 07:30")
        #expect(text.until(F.date(21, 9, 5), now: F.now) == "do pon. 21 gru, 09:05")
        #expect(text.spokenUntil(F.date(21, 9, 5), now: F.now) == "do poniedziałku, 21 grudnia, 09:05")
        #expect(text.countdown(13_320) == Phrase("3\u{00A0}godz.\u{00A0}42\u{00A0}min", spoken: "3 godziny i 42 minuty"))
    }

    @Test func percent() {
        #expect(English().percent(82) == "82%")
        #expect(Polish().percent(82) == "82\u{00A0}%")
    }
}
