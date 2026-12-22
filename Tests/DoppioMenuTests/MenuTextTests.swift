import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// Every notice code, with the reason the menu shows and its kind of row.
@Suite struct NoticeTests {
    static let examples: [(HelperState.Notice, String, MenuText.Cause)] = [
        (.guardTrip(.batteryLow(percent: 19, limitPercent: 20)), "bateria 19\u{00A0}%", .battery),
        (.guardTrip(.batteryTimeLow(limitMinutes: 30)), "zostało mniej niż 30\u{00A0}min baterii", .battery),
        (.guardTrip(.batteryCritical), "krytyczny poziom baterii", .battery),
        (.guardTrip(.overheated), "Mac za gorący", .heat),
        (.guardTrip(.batteryHot(limitCelsius: 45)), "bateria za gorąca", .batteryHeat),
        (.helperCrashed, "awaria pomocnika", .crash),
        (.systemRestarted, "restart systemu", .info),
        (.appGone, "Doppio nie działało", .info),
        (.helperStopped, "pomocnik zatrzymany", .info),
        (.restoredByAnotherProgram, "uśpienie przywrócił inny program", .info),
        // A code of a later version, or version 1 text it did not write.
        (.unknown, "nieznana przyczyna", .info),
    ]

    @Test func reasons() {
        for (notice, reason, cause) in Self.examples {
            #expect(Fixture.pl.noticeReason(notice).shown == reason)
            #expect(notice.cause == cause)
            #expect(notice.isWarning == (cause != .info))
        }
    }

    /// The switch has no default: a new notice does not compile here until it has an example.
    @Test func everyNoticeHasAnExample() {
        var seen = Set<String>()
        for (notice, _, _) in Self.examples {
            switch notice {
            case .guardTrip(let trip):
                switch trip {
                case .batteryLow: seen.insert("batteryLow")
                case .batteryTimeLow: seen.insert("batteryTimeLow")
                case .batteryCritical: seen.insert("batteryCritical")
                case .batteryHot: seen.insert("batteryHot")
                case .overheated: seen.insert("overheated")
                }
            case .helperCrashed: seen.insert("helperCrashed")
            case .systemRestarted: seen.insert("systemRestarted")
            case .helperStopped: seen.insert("helperStopped")
            case .appGone: seen.insert("appGone")
            case .restoredByAnotherProgram: seen.insert("restoredByAnotherProgram")
            case .unknown: seen.insert("unknown")
            }
        }
        #expect(seen.count == 11)
    }

    /// What VoiceOver says when a notice arrives, units spoken.
    @Test func announcements() {
        #expect(Fixture.pl.noticeAnnouncement(.guardTrip(.batteryLow(percent: 19, limitPercent: 20)))
                == "Tryb bez uśpienia zakończony: bateria 19 procent.")
        #expect(Fixture.pl.noticeAnnouncement(.guardTrip(.batteryTimeLow(limitMinutes: 30)))
                == "Tryb bez uśpienia zakończony: zostało mniej niż 30 minut baterii.")
        #expect(Fixture.pl.noticeAnnouncement(.helperCrashed) == "Tryb bez uśpienia zakończony: awaria pomocnika.")
        #expect(Fixture.pl.noticeAnnouncement(.appGone) == "Tryb bez uśpienia zakończony: Doppio nie działało.")
    }

    /// The low-time reason keeps its own spoken form, with the noun that agrees with the count, in the notice
    /// row (with and without the time), the announcement and the blocker row.
    @Test func lowTimeIsSpokenWithItsOwnPlural() {
        let timed = Fixture.pl.content(Fixture.normal(notice: .guardTrip(.batteryTimeLow(limitMinutes: 22))),
                                       noticeAt: Fixture.date(14, 14, 31))
        #expect(plain(timed.header.rows.first?.title) == "Zakończono o 14:31: zostało mniej niż 22 min baterii")
        #expect(timed.header.spoken.hasSuffix("Zakończono o 14:31: zostało mniej niż 22 minuty baterii."))
        let untimed = Fixture.pl.content(Fixture.normal(notice: .guardTrip(.batteryTimeLow(limitMinutes: 1))))
        #expect(untimed.header.spoken.hasSuffix("Zakończono: zostało mniej niż 1 minuta baterii."))
        #expect(Fixture.pl.noticeAnnouncement(.guardTrip(.batteryTimeLow(limitMinutes: 22)))
                == "Tryb bez uśpienia zakończony: zostało mniej niż 22 minuty baterii.")
        let blocked = Fixture.pl.content(Fixture.normal(blocker: .guardTrip(.batteryTimeLow(limitMinutes: 2))))
        #expect(blocked.header.spoken.hasSuffix("Zostało mniej niż 2 minuty baterii. Podłącz zasilacz."))
    }

    @Test func remedyOnlyWhileTheSameCauseBlocks() {
        let battery = HelperState.Notice.guardTrip(.batteryLow(percent: 19, limitPercent: 20))
        let plugIn = "Podłącz zasilacz, aby włączyć ponownie."
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: .batteryBelowEnable(percent: 19, requiredPercent: 25)) == plugIn)
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: .guardTrip(.batteryTimeLow(limitMinutes: 30))) == plugIn)
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: .guardTrip(.batteryCritical)) == plugIn)
        #expect(Fixture.pl.noticeRemedy(.guardTrip(.batteryTimeLow(limitMinutes: 30)),
                                      whileBlockedBy: .batteryBelowEnable(percent: 22, requiredPercent: 25)) == plugIn)
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: nil) == nil)
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: .guardTrip(.overheated)) == nil)
        #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: .guardTrip(.batteryHot(limitCelsius: 45))) == nil)
        for other in [HelperState.EnableBlocker.foreignFlag, .cannotSaveState, .noFlagControl, .unknown] {
            #expect(Fixture.pl.noticeRemedy(battery, whileBlockedBy: other) == nil)
        }
        let batteryHot = HelperState.Notice.guardTrip(.batteryHot(limitCelsius: 45))
        #expect(Fixture.pl.noticeRemedy(batteryHot, whileBlockedBy: .guardTrip(.batteryHot(limitCelsius: 45)))
                == "Poczekaj, aż bateria ostygnie, aby włączyć ponownie.")
        #expect(Fixture.pl.noticeRemedy(batteryHot, whileBlockedBy: .guardTrip(.overheated)) == nil)
        #expect(Fixture.pl.noticeRemedy(.guardTrip(.overheated), whileBlockedBy: .guardTrip(.overheated))
                == "Poczekaj, aż Mac ostygnie, aby włączyć ponownie.")
        for notice in [HelperState.Notice.systemRestarted, .helperCrashed, .unknown] {
            #expect(Fixture.pl.noticeRemedy(notice, whileBlockedBy: .batteryBelowEnable(percent: 10, requiredPercent: 25)) == nil)
        }
    }
}

/// Every blocker code: the header row, the alert's sentence and remedy.
@Suite struct BlockerTests {
    static let examples: [(HelperState.EnableBlocker, (title: String, detail: String?)?, String, String?)] = [
        (.batteryBelowEnable(percent: 22, requiredPercent: 25),
         ("Bateria 22 %: włączenie wymaga 25 %", "Podłącz zasilacz albo naładuj baterię."),
         "Bateria 22 %: włączenie wymaga 25 %.", "Podłącz zasilacz albo naładuj baterię."),
        (.guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
         ("Bateria 19 %: włączenie wymaga 25 %", "Podłącz zasilacz albo naładuj baterię."),
         "Tryb bez uśpienia jest niedostępny: bateria 19 %.", "Podłącz zasilacz albo naładuj baterię."),
        (.guardTrip(.batteryTimeLow(limitMinutes: 30)), ("Zostało mniej niż 30 min baterii", "Podłącz zasilacz."),
         "Tryb bez uśpienia jest niedostępny: zostało mniej niż 30 min baterii.", "Podłącz zasilacz."),
        (.guardTrip(.batteryCritical), ("Poziom baterii jest krytyczny", "Podłącz zasilacz."),
         "Tryb bez uśpienia jest niedostępny: krytyczny poziom baterii.", "Podłącz zasilacz."),
        (.guardTrip(.batteryHot(limitCelsius: 45)), ("Bateria jest za gorąca", "Poczekaj, aż ostygnie."),
         "Tryb bez uśpienia jest niedostępny: bateria za gorąca.", "Poczekaj, aż bateria ostygnie."),
        (.guardTrip(.overheated), ("Mac jest za gorący", "Poczekaj, aż ostygnie."),
         "Tryb bez uśpienia jest niedostępny: Mac za gorący.", "Poczekaj, aż Mac ostygnie."),
        (.foreignFlag, nil, "Uśpienie wyłączył inny program.", "Wybierz „Przywróć uśpienie”."),
        (.cannotSaveState, ("Pomocnik Doppio nie może zapisać stanu", "Wybierz „Instrukcja awaryjna”."),
         "Pomocnik Doppio nie może zapisać stanu.", nil),
        (.noFlagControl, ("Doppio nie ma kontroli nad uśpieniem", "Wybierz „Instrukcja awaryjna”."),
         "Doppio nie ma kontroli nad uśpieniem.", nil),
        (.unknown, ("Tryb bez uśpienia jest niedostępny", "Wybierz „Instrukcja awaryjna”."), "Pomocnik Doppio odmówił.", nil),
    ]

    @Test func rowsSentencesAndRemedies() {
        for (blocker, row, sentence, remedy) in Self.examples {
            let shown = Fixture.pl.blockerRow(blocker)
            #expect(plain(shown?.title.shown) == row?.title, "\(blocker)")
            #expect(plain(shown?.detail.shown) == row?.detail, "\(blocker)")
            #expect(plain(Fixture.pl.blockerSentence(blocker)) == sentence, "\(blocker)")
            #expect(Fixture.pl.blockerRemedy(blocker) == remedy, "\(blocker)")
        }
    }

    /// Which notices a blocker pairs with for the remedy; nil for blockers that are no guard.
    @Test func causes() {
        #expect(HelperState.EnableBlocker.batteryBelowEnable(percent: 22, requiredPercent: 25).cause == .battery)
        #expect(HelperState.EnableBlocker.guardTrip(.batteryCritical).cause == .battery)
        #expect(HelperState.EnableBlocker.guardTrip(.batteryHot(limitCelsius: 45)).cause == .batteryHeat)
        #expect(HelperState.EnableBlocker.guardTrip(.overheated).cause == .heat)
        for blocker in [HelperState.EnableBlocker.foreignFlag, .cannotSaveState, .noFlagControl, .unknown] {
            #expect(blocker.cause == nil)
        }
    }

    @Test func everyBlockerHasAnExample() {
        var seen = Set<String>()
        for (blocker, _, _, _) in Self.examples {
            switch blocker {
            case .cannotSaveState: seen.insert("cannotSaveState")
            case .noFlagControl: seen.insert("noFlagControl")
            case .foreignFlag: seen.insert("foreignFlag")
            case .batteryBelowEnable: seen.insert("batteryBelowEnable")
            case .guardTrip(let trip): seen.insert("guardTrip \(trip)")
            case .unknown: seen.insert("unknown")
            }
        }
        #expect(seen.count == 10)
    }
}

@Suite struct BatteryFirstTests {
    typealias F = Fixture

    @Test func cutoffAt45Percent() throws {
        let cutoff = try #require(MenuText.batteryCutoff(F.battery(45, tte: 166), now: F.now))
        #expect(cutoff == F.date(14, 16, 40))
    }

    @Test func noWarningRowWhenTheLimitComesFirstOrNothingIsKnown() {
        func rows(_ state: HelperState) -> [String] { F.pl.content(state).header.rows.map(\.summary) }
        let guardRow = "Tryb bez uśpienia kończy się poniżej 20 %."
        // Estimate 16:40 is not before 16:45 − 10 min.
        #expect(rows(F.noSleep(until: F.date(14, 16, 45), F.battery(45, tte: 166))) == ["battery.50percent | Bateria 45 % | \(guardRow)"])
        #expect(rows(F.noSleep(until: F.date(14, 18, 50), F.adapter)) == ["battery.100percent.bolt | Zasilacz · bateria 100 %"])
        #expect(rows(F.noSleep(until: F.date(14, 18, 50), F.battery(45, tte: nil))) == ["battery.50percent | Bateria 45 % | \(guardRow)"])
        #expect(rows(F.noSleep(F.battery(45, tte: 166))) == ["battery.50percent | Bateria 45 % | \(guardRow)"])
    }

    @Test func soon() {
        let c = F.pl.content(F.noSleep(until: F.date(14, 18, 50), F.battery(21, tte: 40)))
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Tryb bez uśpienia wkrótce się kończy | Bateria 21 %. Podłącz zasilacz.",
        ])
    }
}

@Suite struct LimitWindowTests {
    typealias F = Fixture

    @Test func targetToday() {
        let target = MenuText.windowTarget(ClockTime(hour: 18, minute: 50), now: F.now, calendar: F.calendar)
        #expect(target == F.date(14, 18, 50))
        #expect(Fixture.pl.dialDay(target: target, now: F.now) == "Dzisiaj")
        #expect(plain(Fixture.pl.dialCountdown(target: target, now: F.now)) == "za 3 godz. 42 min")
        #expect(Fixture.pl.spokenWindowPreview(target: target, now: F.now) == "Dzisiaj, za 3 godziny i 42 minuty")
    }

    @Test func earlierTimeMeansTomorrow() {
        let target = MenuText.windowTarget(ClockTime(hour: 7, minute: 30), now: F.now, calendar: F.calendar)
        #expect(target == F.date(15, 7, 30))
        #expect(Fixture.pl.dialDay(target: target, now: F.now) == "Jutro")
        #expect(plain(Fixture.pl.dialCountdown(target: target, now: F.now)) == "za 16 godz. 22 min")
    }

    /// After "za" VoiceOver says the countdown in the accusative ("1 godzinę", "1 minutę"); the text is unchanged.
    @Test func spokenPreviewTakesTheAccusative() {
        let today = MenuText.windowTarget(ClockTime(hour: 16, minute: 10), now: F.now, calendar: F.calendar)
        #expect(plain(Fixture.pl.dialCountdown(target: today, now: F.now)) == "za 1 godz. 2 min")
        #expect(Fixture.pl.spokenWindowPreview(target: today, now: F.now) == "Dzisiaj, za 1 godzinę i 2 minuty")
        #expect(Fixture.pl.spokenDialValue(target: today, now: F.now) == "16:10, Dzisiaj, za 1 godzinę i 2 minuty")
        let oneMinute = MenuText.windowTarget(ClockTime(hour: 15, minute: 9), now: F.now, calendar: F.calendar)
        #expect(Fixture.pl.spokenWindowPreview(target: oneMinute, now: F.now) == "Dzisiaj, za 1 minutę")
        #expect(Fixture.pl.dialCountdownPhrase(target: oneMinute, now: F.now).spoken == "za 1 minutę")
        let tomorrow = MenuText.windowTarget(ClockTime(hour: 12, minute: 9), now: F.now, calendar: F.calendar)
        #expect(Fixture.pl.dialDay(target: tomorrow, now: F.now) == "Jutro")
        #expect(plain(Fixture.pl.dialCountdown(target: tomorrow, now: F.now)) == "za 21 godz. 1 min")
        #expect(Fixture.pl.spokenWindowPreview(target: tomorrow, now: F.now) == "Jutro, za 21 godzin i 1 minutę")
    }

    @Test func lessThanAMinuteAheadMeansTomorrow() {
        let now = F.date(14, 15, 8, 30)
        #expect(MenuText.windowTarget(ClockTime(hour: 15, minute: 9), now: now, calendar: F.calendar) == F.date(15, 15, 9))
        #expect(MenuText.windowTarget(ClockTime(hour: 15, minute: 10), now: now, calendar: F.calendar) == F.date(14, 15, 10))
        #expect(MenuText.windowTarget(ClockTime(hour: 15, minute: 8), now: now, calendar: F.calendar) == F.date(15, 15, 8))
    }

    @Test func startValue() {
        func start(draft: ClockTime? = nil, end: Date? = nil, last: Int = 0, now: Date = F.now) -> ClockTime {
            MenuText.windowStart(draft: draft, currentEnd: end, lastLimitMinutes: last, now: now, calendar: F.calendar)
        }
        #expect(start(draft: ClockTime(hour: 6, minute: 15), end: F.date(14, 18, 50)) == ClockTime(hour: 6, minute: 15))
        #expect(start(end: F.date(14, 18, 50)) == ClockTime(hour: 18, minute: 50))
        #expect(start() == ClockTime(hour: 16, minute: 10))
        #expect(start(last: 120) == ClockTime(hour: 17, minute: 10))
        #expect(start(last: 60, now: F.date(14, 15, 5)) == ClockTime(hour: 16, minute: 5))
        #expect(start(last: 60, now: F.date(14, 23, 58)) == ClockTime(hour: 1, minute: 0))
    }

    @Test func extendByAnHour() {
        #expect(MenuText.extendedDuration(deadline: F.date(14, 18, 50), now: F.now) == 16_920)
    }
}

@Suite struct EndFormatTests {
    typealias F = Fixture

    @Test func untilTodayTomorrowAndLater() {
        #expect(Fixture.pl.until(F.date(14, 18, 50), now: F.now) == "do 18:50")
        #expect(Fixture.pl.until(F.date(15, 7, 30), now: F.now) == "do jutra, 07:30")
        #expect(Fixture.pl.until(F.date(17, 9, 5), now: F.now) == "do czw. 17 gru, 09:05")
        #expect(Fixture.pl.spokenUntil(F.date(17, 9, 5), now: F.now) == "do czwartku, 17 grudnia, 09:05")
        #expect(Fixture.pl.spokenUntil(F.date(15, 7, 30), now: F.now) == "do jutra, 07:30")
    }

    @Test func countdownUsesNoBreakSpaces() {
        #expect(Fixture.pl.countdown(3 * 3600 + 42 * 60).shown == "3\u{00A0}godz.\u{00A0}42\u{00A0}min")
        #expect(Fixture.pl.countdown(41 * 60 + 1).shown == "42\u{00A0}min")
    }

    /// The verb before the countdown agrees with its first number: „Została” for 1, „Zostały” for 2–4 and
    /// 22–24 (not 12–14), „Zostało” otherwise; shown and spoken alike.
    @Test(arguments: [
        (3_900, "Została 1 godz. 5 min", "Została 1 godzina i 5 minut"),
        (60, "Została 1 min", "Została 1 minuta"),
        (13_320, "Zostały 3 godz. 42 min", "Zostały 3 godziny i 42 minuty"),
        (2_520, "Zostały 42 min", "Zostały 42 minuty"),
        (79_260, "Zostały 22 godz. 1 min", "Zostały 22 godziny i 1 minuta"),
        (18_000, "Zostało 5 godz.", "Zostało 5 godzin"),
        (43_200, "Zostało 12 godz.", "Zostało 12 godzin"),
        (75_660, "Zostało 21 godz. 1 min", "Zostało 21 godzin i 1 minuta"),
        (1_800, "Zostało 30 min", "Zostało 30 minut"),
    ])
    func timeLeftAgreesWithTheCount(_ example: (Int, String, String)) {
        let line = Fixture.pl.words.timeLeft(Fixture.pl.countdown(TimeInterval(example.0)))
        #expect(plain(line.shown) == example.1)
        #expect(line.spoken == example.2)
    }

    @Test func spokenExpandsUnits() {
        #expect(Fixture.pl.words.spoken("Zasilacz · bateria 100\u{00A0}%") == "Zasilacz, bateria 100 procent")
        #expect(Fixture.pl.words.spoken("Tryb bez uśpienia kończy się poniżej 20\u{00A0}%.")
                == "Tryb bez uśpienia kończy się poniżej 20 procent.")
        // Other no-break spaces become plain ones; a count whose noun changes has a spoken form of its own.
        #expect(Fixture.pl.words.spoken("zostało mniej niż 30\u{00A0}min baterii") == "zostało mniej niż 30 min baterii")
        #expect(MenuText.sentences(["Łączenie z pomocnikiem…", "Tryb normalny", "Koniec."])
                == "Łączenie z pomocnikiem… Tryb normalny. Koniec.")
    }

    @Test func announcements() {
        let on = Fixture.noSleep(until: F.date(14, 18, 50))
        #expect(Fixture.pl.announcement(.enable, state: on, now: F.now) == "Tryb bez uśpienia włączony do 18:50.")
        #expect(Fixture.pl.announcement(.enable, state: Fixture.noSleep(), now: F.now)
                == "Tryb bez uśpienia włączony, bez limitu.")
        #expect(Fixture.pl.announcement(.changeLimit, state: Fixture.noSleep(until: F.date(14, 19, 50)), now: F.now) == "Limit: do 19:50.")
        #expect(Fixture.pl.announcement(.changeLimit, state: Fixture.noSleep(), now: F.now) == "Bez limitu.")
        #expect(Fixture.pl.announcement(.disable, state: Fixture.normal(), now: F.now) == "Tryb bez uśpienia wyłączony.")
        #expect(Fixture.pl.announcement(.dismissNotice, state: Fixture.normal(), now: F.now) == "Komunikat usunięty.")
        #expect(Fixture.pl.announcement(.restoreForeignFlag, state: Fixture.normal(), now: F.now)
                == "Uśpienie przywrócone.")
    }
}

@Suite struct AlertTests {
    typealias F = Fixture

    func refused(_ refusal: HelperReply.Refusal?, _ state: HelperState) -> CommandRunner.Result {
        .reply(HelperReply(outcome: .refused, refusal: refusal, state: state))
    }

    @Test(arguments: [
        (HelperState.EnableBlocker.batteryBelowEnable(percent: 22, requiredPercent: 25),
         "Bateria 22\u{00A0}%: włączenie wymaga 25\u{00A0}%.", "Podłącz zasilacz albo naładuj baterię."),
        (.guardTrip(.overheated), "Tryb bez uśpienia jest niedostępny: Mac za gorący.", "Poczekaj, aż Mac ostygnie."),
        (.guardTrip(.batteryHot(limitCelsius: 45)), "Tryb bez uśpienia jest niedostępny: bateria za gorąca.",
         "Poczekaj, aż bateria ostygnie."),
        (.guardTrip(.batteryCritical), "Tryb bez uśpienia jest niedostępny: krytyczny poziom baterii.", "Podłącz zasilacz."),
        (.guardTrip(.batteryTimeLow(limitMinutes: 30)),
         "Tryb bez uśpienia jest niedostępny: zostało mniej niż 30\u{00A0}min baterii.", "Podłącz zasilacz."),
    ])
    func blockedRefusalsAddTheRemedy(_ example: (HelperState.EnableBlocker, String, String)) throws {
        let alert = try #require(Fixture.pl.alert(.enable, refused(.blocked(example.0), F.normal(blocker: example.0))))
        #expect(alert.title == "Nie można włączyć trybu bez uśpienia")
        #expect(alert.text == "\(example.1) \(example.2)")
        #expect(!alert.offersGuide)
    }

    @Test func foreignFlagPointsToRestoring() throws {
        let state = F.normal(foreignFlag: true, blocker: .foreignFlag)
        let alert = try #require(Fixture.pl.alert(.enable, refused(.blocked(.foreignFlag), state)))
        #expect(alert.text == "Uśpienie wyłączył inny program. Wybierz „Przywróć uśpienie”.")
        #expect(!alert.offersGuide)
    }

    @Test func conflict() throws {
        let alert = try #require(Fixture.pl.alert(.changeLimit, .reply(HelperReply(outcome: .conflict, state: F.noSleep()))))
        #expect(alert.title == "Nie można zmienić limitu")
        #expect(alert.text == "Stan zmienił się w tej samej chwili. Wybierz jeszcze raz.")
        #expect(!alert.offersGuide)
    }

    @Test(arguments: [
        (HelperReply.Refusal.blocked(.cannotSaveState), "Pomocnik Doppio nie może zapisać stanu."),
        (.blocked(.noFlagControl), "Doppio nie ma kontroli nad uśpieniem."),
        (.restoreFailed, "Uśpienie może być nadal wyłączone."),
    ])
    func helperErrorsOfferTheGuide(_ example: (HelperReply.Refusal, String)) throws {
        let alert = try #require(Fixture.pl.alert(.restoreForeignFlag, refused(example.0, F.normal())))
        #expect(alert.title == "Nie można przywrócić uśpienia")
        #expect(alert.text == "\(example.1) Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
    }

    @Test func noAnswerOffersTheGuide() throws {
        let alert = try #require(Fixture.pl.alert(.disable, .noAnswer))
        #expect(alert.title == "Nie można wyłączyć trybu bez uśpienia")
        #expect(alert.text == "Pomocnik Doppio nie odpowiada. Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
    }

    @Test func otherRefusalsHaveNoRemedy() throws {
        let alert = try #require(Fixture.pl.alert(.restoreForeignFlag, refused(.notInNormalMode, F.noSleep())))
        #expect(alert.text == "Najpierw wróć do trybu normalnego.")
        #expect(!alert.offersGuide)
        // A blocker that is not the reason adds no remedy.
        let blocked = F.normal(F.battery(22), blocker: .batteryBelowEnable(percent: 22, requiredPercent: 25))
        #expect(try #require(Fixture.pl.alert(.enable, refused(.limitTooShort(minimumMinutes: 1), blocked))).text
                == "Ustaw co najmniej 1 minutę.")
        #expect(Fixture.pl.alert(.dismissNotice, refused(.notInNormalMode, F.normal()))?.title == "Nie można usunąć komunikatu")
    }

    /// No reason, or one this build cannot read: the helper refused, nothing more.
    @Test func aRefusalWithoutAReadableReason() throws {
        for refusal in [nil, HelperReply.Refusal.blocked(.unknown)] {
            let alert = try #require(Fixture.pl.alert(.enable, refused(refusal, F.normal())))
            #expect(alert.text == "Pomocnik Doppio odmówił.")
            #expect(!alert.offersGuide)
        }
    }

    @Test(arguments: [(1, "minutę"), (2, "minuty"), (4, "minuty"), (5, "minut"), (12, "minut"), (14, "minut"),
                      (21, "minut"), (22, "minuty"), (25, "minut"), (104, "minuty"), (112, "minut")])
    func limitTooShortInflectsMinutes(_ example: (Int, String)) {
        #expect(Fixture.pl.words.limitTooShort(minutes: example.0) == "Ustaw co najmniej \(example.0) \(example.1).")
    }

    /// Every refusal code has Polish text, and only the helper's own errors offer the guide.
    @Test func everyRefusalIsWorded() {
        let refusals: [HelperReply.Refusal] = [.limitTooShort(minimumMinutes: 1), .notInNormalMode, .restoreFailed]
            + BlockerTests.examples.map { .blocked($0.0) }
        for refusal in refusals {
            let (text, offersGuide) = Fixture.pl.refusal(refusal)
            #expect(!text.isEmpty)
            let guide: Bool
            switch refusal {
            case .restoreFailed, .blocked(.cannotSaveState), .blocked(.noFlagControl): guide = true
            case .limitTooShort, .notInNormalMode, .blocked: guide = false
            }
            #expect(offersGuide == guide, "\(refusal)")
            #expect(text.hasSuffix("Wybierz „Instrukcja awaryjna”.") == guide, "\(refusal)")
        }
    }

    @Test func successAndVersionMismatchNeedNoAlert() {
        #expect(Fixture.pl.alert(.enable, .reply(HelperReply(outcome: .ok, state: F.noSleep()))) == nil)
        #expect(Fixture.pl.alert(.enable, .reply(HelperReply(outcome: .protocolMismatch, state: F.normal()))) == nil)
    }
}
