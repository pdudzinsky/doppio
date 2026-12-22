import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// The menu's states at 15:08, numbered like the scenarios in Sources/Doppio/Snapshot.swift: 1–7 and x1–x6.
@Suite struct MenuContentStateTests {
    typealias F = Fixture

    @Test func state1Normal() {
        let c = F.pl.content(F.normal())
        #expect(c.icon == IconState(mode: .normal, badge: .none, connecting: false))
        #expect(c.statusDescription == "Doppio – tryb normalny")
        #expect(c.header.glyph == .normal)
        #expect(c.header.title == "Tryb normalny")
        #expect(c.header.lines == ["Mac zaśnie po zamknięciu klapy."])
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Bateria 82 %"])
        #expect(c.header.rows[0].title == "Bateria 82\u{00A0}%")
        #expect(c.header.rows[0].style == .info)
        #expect(plain(c.header.spoken) == "Tryb normalny. Mac zaśnie po zamknięciu klapy. Bateria 82 procent.")
        #expect(c.problemSeparatorHidden)
        #expect(c.mode.title == "Włącz tryb bez uśpienia")
        #expect(c.mode.image == .startCup)
        #expect(c.mode.enabled)
        #expect(c.mode.command == .start(nil))
        #expect(c.limit.title == "Włącz z limitem")
        #expect(c.limit.enabled)
        #expect(c.recoveryGuide.enabled)
        #expect(c.quit.subtitle == nil)
        // terminate:, not a command of ours.
        #expect(c.quit.command == nil)
    }

    @Test func state2StartWithLimit() {
        let s = F.pl.content(F.normal()).submenu
        #expect(!s.showsStateColumn)
        #expect(s.extend.hidden && s.noLimit.hidden && s.topSeparatorHidden)
        #expect(s.presets.map(\.title) == ["Przez 1 godzinę", "Przez 2 godziny", "Przez 4 godziny"])
        #expect(s.presets.map(\.badge) == ["do 16:08", "do 17:08", "do 19:08"])
        #expect(s.presets.map(\.accessibilityLabel) == [
            "Włącz na 1 godzinę, do 16:08", "Włącz na 2 godziny, do 17:08", "Włącz na 4 godziny, do 19:08",
        ])
        #expect(s.presets.map(\.command) == [.start(3600), .start(7200), .start(14_400)])
        #expect(s.presets.allSatisfy { $0.visibleAndEnabled })
        #expect(s.custom.title == "Do wybranej godziny…")
        #expect(s.custom.visibleAndEnabled && s.custom.command == .showLimitWindow)
    }

    @Test func presetEndsPastMidnightSayTomorrow() {
        let s = F.pl.content(F.normal(), now: F.date(14, 22, 30)).submenu
        #expect(s.presets.map(\.badge) == ["do 23:30", "do jutra, 00:30", "do jutra, 02:30"])
        #expect(s.presets[1].accessibilityLabel == "Włącz na 2 godziny, do jutra, 00:30")
    }

    @Test func state3NoSleepWithoutLimit() {
        let c = F.pl.content(F.noSleep())
        #expect(c.icon == IconState(mode: .awake, badge: .none, connecting: false))
        #expect(c.statusDescription == "Doppio – bez uśpienia, bez limitu")
        #expect(c.header.glyph == .awake)
        #expect(c.header.title == "Bez uśpienia, bez limitu")
        #expect(c.header.lines == ["Mac nie zaśnie po zamknięciu klapy."])
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Bateria 82 % | Tryb bez uśpienia kończy się poniżej 20 %."])
        #expect(plain(c.header.spoken) == "Bez uśpienia, bez limitu. Mac nie zaśnie po zamknięciu klapy. "
            + "Bateria 82 procent. Tryb bez uśpienia kończy się poniżej 20 procent.")
        #expect(c.mode.title == "Wyłącz tryb bez uśpienia")
        #expect(c.mode.image == .stopCup)
        #expect(c.mode.visibleAndEnabled && c.mode.command == .stop)
        #expect(c.limit.title == "Zmień limit")
        #expect(c.quit.subtitle == "Wyłączy tryb bez uśpienia")
        let s = c.submenu
        #expect(s.showsStateColumn)
        #expect(s.extend.hidden)
        #expect(!s.noLimit.hidden && s.noLimit.checked && s.noLimit.enabled && s.noLimit.command == nil)
        #expect(!s.topSeparatorHidden)
        #expect(s.presets.map(\.accessibilityLabel) == [
            "Zmień limit na 1 godzinę, do 16:08", "Zmień limit na 2 godziny, do 17:08", "Zmień limit na 4 godziny, do 19:08",
        ])
        #expect(s.presets.map(\.command) == [.setLimit(3600), .setLimit(7200), .setLimit(14_400)])
    }

    @Test func state4NoSleepWithLimit() {
        let c = F.pl.content(F.noSleep(until: F.date(14, 18, 50), F.battery(64, tte: 600)))
        #expect(c.icon == IconState(mode: .awake, badge: .none, connecting: false))
        #expect(c.statusDescription == "Doppio – bez uśpienia do 18:50")
        #expect(c.header.title == "Bez uśpienia do 18:50")
        #expect(plain(c.header.lines) == ["Zostały 3 godz. 42 min", "Mac nie zaśnie po zamknięciu klapy."])
        #expect(c.header.lines[0] == "Zostały 3\u{00A0}godz.\u{00A0}42\u{00A0}min")
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Bateria 64 % | Tryb bez uśpienia kończy się poniżej 20 %."])
        #expect(plain(c.header.spoken) == "Bez uśpienia do 18:50. Zostały 3 godziny i 42 minuty. "
            + "Mac nie zaśnie po zamknięciu klapy. Bateria 64 procent. Tryb bez uśpienia kończy się poniżej 20 procent.")
        #expect(c.quit.subtitle == "Wyłączy tryb bez uśpienia")
    }

    @Test func state4EndsOnOtherDays() {
        let tomorrow = F.pl.content(F.noSleep(until: F.date(15, 7, 30)))
        #expect(tomorrow.header.title == "Bez uśpienia do jutra, 07:30")
        #expect(tomorrow.statusDescription == "Doppio – bez uśpienia do jutra, 07:30")
        let later = F.pl.content(F.noSleep(until: F.date(17, 9, 5)))
        #expect(later.header.title == "Bez uśpienia do czw. 17 gru, 09:05")
        #expect(later.header.spoken.hasPrefix("Bez uśpienia do czwartku, 17 grudnia, 09:05."))
    }

    @Test func state5Blocked() {
        let c = F.pl.content(F.normal(F.battery(22), blocker: .batteryBelowEnable(percent: 22, requiredPercent: 25)))
        #expect(c.icon == IconState(mode: .normal, badge: .none, connecting: false))
        #expect(c.statusDescription == "Doppio – tryb normalny")
        #expect(c.header.title == "Tryb normalny")
        #expect(c.header.lines == ["Mac zaśnie po zamknięciu klapy."])
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Bateria 22 %: włączenie wymaga 25 % | Podłącz zasilacz albo naładuj baterię.",
        ])
        #expect(c.header.rows[0].style == .warning)
        #expect(plain(c.header.spoken) == "Tryb normalny. Mac zaśnie po zamknięciu klapy. "
            + "Bateria 22 procent: włączenie wymaga 25 procent. Podłącz zasilacz albo naładuj baterię.")
        #expect(!c.mode.enabled)
        #expect(c.limit.enabled)
        #expect(c.submenu.presets.allSatisfy { !$0.enabled && !$0.hidden })
        #expect(!c.submenu.custom.enabled)
        #expect(c.problemSeparatorHidden)
    }

    @Test func state6EndedByTheGuard() {
        let c = F.pl.content(F.normal(F.battery(19), notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
                                   blocker: .batteryBelowEnable(percent: 19, requiredPercent: 25)),
                          unread: true, noticeAt: F.date(14, 14, 31))
        #expect(c.icon == IconState(mode: .normal, badge: .notice, connecting: false))
        #expect(plain(c.statusDescription) == "Doppio – tryb bez uśpienia zakończony o 14:31 (bateria 19 %)")
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Zakończono o 14:31: bateria 19 % | Podłącz zasilacz, aby włączyć ponownie.",
        ])
        #expect(plain(c.header.spoken) == "Tryb normalny. Mac zaśnie po zamknięciu klapy. "
            + "Zakończono o 14:31: bateria 19 procent. Podłącz zasilacz, aby włączyć ponownie.")
        #expect(!c.hideNotice.hidden && c.hideNotice.enabled && c.hideNotice.command == .dismissNotice)
        #expect(c.restoreSleep.hidden && c.copyCommand.hidden)
        #expect(!c.problemSeparatorHidden)
        #expect(!c.mode.enabled)
    }

    @Test func state6AfterPluggingInKeepsTheNoticeWithoutTheRemedy() {
        let c = F.pl.content(F.normal(F.adapter, notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20))),
                          noticeAt: F.date(14, 14, 31))
        #expect(c.icon.badge == .none)
        #expect(c.header.rows.map(\.summary) == ["exclamationmark.triangle.fill | Zakończono o 14:31: bateria 19 %"])
        #expect(c.mode.enabled)
        #expect(!c.hideNotice.hidden)
    }

    @Test func state7HelperNotRunning() {
        let c = F.pl.content(nil, link: .problem(.notRunning))
        #expect(c.icon == IconState(mode: .normal, badge: .alert, connecting: false))
        #expect(c.statusDescription == "Doppio – pomocnik nie działa")
        #expect(c.header.glyph == .unknown)
        #expect(c.header.title == "Pomocnik Doppio nie działa")
        #expect(c.header.lines == ["Nie wiadomo, czy Mac zaśnie.", "Wybierz „Instrukcja awaryjna”."])
        #expect(c.header.rows.map(\.title) == ["Ponowne łączenie…"])
        #expect(c.header.rows[0].spinner)
        #expect(c.header.spoken == "Pomocnik Doppio nie działa. Nie wiadomo, czy Mac zaśnie. "
            + "Wybierz „Instrukcja awaryjna”. Ponowne łączenie…")
        #expect(!c.copyCommand.hidden && c.copyCommand.enabled)
        #expect(c.copyCommand.subtitle == "sudo pmset -a disablesleep 0")
        #expect(c.restoreSleep.hidden && c.hideNotice.hidden)
        #expect(c.mode.title == "Włącz tryb bez uśpienia" && !c.mode.enabled)
        #expect(c.submenu.presets.allSatisfy { !$0.enabled })
        #expect(c.recoveryGuide.enabled && c.quit.enabled)
    }

    @Test(arguments: [
        (LinkProblem.notResponding, "Pomocnik Doppio nie odpowiada", "pomocnik nie odpowiada",
         ["Nie wiadomo, czy Mac zaśnie.", "Wybierz „Instrukcja awaryjna”."], ["Oczekiwanie na odpowiedź…"]),
        (.otherVersion, "Pomocnik Doppio ma inną wersję", "pomocnik ma inną wersję",
         ["Nie wiadomo, czy Mac zaśnie.", "Zainstaluj Doppio ponownie.", "Wybierz „Instrukcja awaryjna”."], []),
        (.unreadable, "Pomocnik Doppio odpowiada błędnie", "pomocnik odpowiada błędnie",
         ["Nie wiadomo, czy Mac zaśnie.", "Wybierz „Instrukcja awaryjna”."], []),
    ])
    func otherLinkProblems(_ example: (LinkProblem, String, String, [String], [String])) {
        let c = F.pl.content(nil, link: .problem(example.0))
        #expect(c.icon.badge == .alert)
        #expect(c.header.title == example.1)
        #expect(c.statusDescription == "Doppio – \(example.2)")
        #expect(c.header.lines == example.3)
        #expect(c.header.rows.map(\.title) == example.4)
        #expect(!c.copyCommand.hidden)
    }

    @Test func x1Connecting() {
        let c = F.pl.content(nil, link: .connecting)
        #expect(c.icon == IconState(mode: .normal, badge: .none, connecting: true))
        #expect(c.statusDescription == "Doppio – łączenie z pomocnikiem")
        #expect(c.header.glyph == .connecting)
        #expect(c.header.title == "Łączenie z pomocnikiem…")
        #expect(c.header.lines == ["Nie wiadomo jeszcze, czy Mac zaśnie."])
        #expect(c.header.rows.isEmpty)
        #expect(c.header.spoken == "Łączenie z pomocnikiem… Nie wiadomo jeszcze, czy Mac zaśnie.")
        #expect(c.problemSeparatorHidden)
        #expect(!c.mode.enabled)
        // Ready, but no state yet, is still connecting.
        #expect(F.pl.content(nil, link: .ready).header.title == "Łączenie z pomocnikiem…")
    }

    @Test func x2LimitWindowInNormalMode() {
        let target = MenuText.windowTarget(ClockTime(hour: 18, minute: 50), now: F.now, calendar: F.calendar)
        #expect(Fixture.pl.limitWindowTitle(noSleep: false) == "Włącz z limitem")
        #expect(Fixture.pl.limitWindowCommit(noSleep: false) == "Włącz")
        #expect(Fixture.pl.dialDayCaption(target: target, now: F.now) == "DZISIAJ")
        #expect(Fixture.pl.dialTime(target) == "18:50")
        #expect(plain(Fixture.pl.dialCountdown(target: target, now: F.now)) == "za 3 godz. 42 min")
    }

    @Test func x3ChangeLimit() {
        let s = F.pl.content(F.noSleep(until: F.date(14, 18, 50))).submenu
        #expect(!s.showsStateColumn)
        #expect(s.extend.visibleAndEnabled)
        #expect(s.extend.title == "Przedłuż o godzinę")
        #expect(s.extend.badge == "do 19:50")
        // The badge and the command share one end.
        #expect(MenuText.extendedEnd(deadline: F.date(14, 18, 50)) == F.date(14, 19, 50))
        #expect(s.extend.accessibilityLabel == "Przedłuż o godzinę, do 19:50")
        #expect(s.extend.command == .extendLimit)
        #expect(s.noLimit.visibleAndEnabled && !s.noLimit.checked && s.noLimit.command == .removeLimit)
        #expect(!s.topSeparatorHidden)
        #expect(s.presets.map(\.badge) == ["do 16:08", "do 17:08", "do 19:08"])
        #expect(s.presets.allSatisfy { $0.visibleAndEnabled })
        #expect(s.custom.visibleAndEnabled)
    }

    @Test func x4LimitWindowChangingToTomorrow() {
        let target = MenuText.windowTarget(ClockTime(hour: 7, minute: 30), now: F.now, calendar: F.calendar)
        #expect(Fixture.pl.limitWindowTitle(noSleep: true) == "Zmień limit")
        #expect(Fixture.pl.limitWindowCommit(noSleep: true) == "Zmień")
        #expect(Fixture.pl.dialDayCaption(target: target, now: F.now) == "JUTRO")
        #expect(Fixture.pl.dialTime(target) == "07:30")
        #expect(plain(Fixture.pl.dialCountdown(target: target, now: F.now)) == "za 16 godz. 22 min")
        #expect(Fixture.pl.currentLimit(F.date(14, 18, 50), now: F.now) == "Obecnie do 18:50")
        #expect(Fixture.pl.currentLimit(nil, now: F.now) == "Obecnie bez limitu")
    }

    @Test func x5BatteryFirst() {
        let c = F.pl.content(F.noSleep(until: F.date(14, 18, 50), F.battery(45, tte: 166)))
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Tryb bez uśpienia kończy się około 16:40 | Bateria 45 %. Podłącz zasilacz.",
        ])
        #expect(c.header.rows[0].style == .warning)
        #expect(plain(c.header.spoken) == "Bez uśpienia do 18:50. Zostały 3 godziny i 42 minuty. "
            + "Mac nie zaśnie po zamknięciu klapy. Tryb bez uśpienia kończy się około 16:40. Bateria 45 procent. Podłącz zasilacz.")
    }

    @Test func x6ForeignFlag() {
        let c = F.pl.content(F.normal(foreignFlag: true, blocker: .foreignFlag))
        #expect(c.icon == IconState(mode: .normal, badge: .alert, connecting: false))
        #expect(c.statusDescription == "Doppio – uśpienie wyłączył inny program")
        #expect(c.header.title == "Uśpienie wyłączył inny program")
        #expect(c.header.lines == ["Mac nie zaśnie po zamknięciu klapy."])
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Bateria 82 %"])
        #expect(plain(c.header.spoken) == "Uśpienie wyłączył inny program. Mac nie zaśnie po zamknięciu klapy. Bateria 82 procent.")
        #expect(!c.restoreSleep.hidden && c.restoreSleep.enabled && c.restoreSleep.command == .restoreForeignFlag)
        #expect(c.copyCommand.hidden && c.hideNotice.hidden)
        #expect(!c.mode.enabled)
        #expect(c.submenu.presets.allSatisfy { !$0.enabled })
    }
}

@Suite struct MenuContentRuleTests {
    typealias F = Fixture

    @Test func noControlOverTheFlag() {
        let c = F.pl.content(F.noSleep(flagControlOK: false))
        #expect(c.icon == IconState(mode: .awake, badge: .alert, connecting: false))
        #expect(c.statusDescription == "Doppio – brak kontroli nad uśpieniem")
        #expect(c.header.lines == ["Nie wiadomo, czy Mac zaśnie."])
        #expect(c.header.rows.first?.summary == "exclamationmark.triangle.fill | Doppio nie ma kontroli nad uśpieniem | "
            + "Uśpienie może pozostać wyłączone. Użyj polecenia awaryjnego.")
        #expect(!c.copyCommand.hidden)
        let normal = F.pl.content(F.normal(flagControlOK: false))
        #expect(normal.header.lines == ["Nie wiadomo, czy Mac zaśnie."])
        // The warning takes the battery row's place.
        #expect(normal.header.rows.map(\.title) == ["Doppio nie ma kontroli nad uśpieniem"])
    }

    @Test func saveErrorBlocksWithAnAlertBadge() {
        let c = F.pl.content(F.normal(blocker: .cannotSaveState))
        #expect(c.icon.badge == .alert)
        #expect(c.statusDescription == "Doppio – pomocnik nie może zapisać stanu")
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Pomocnik Doppio nie może zapisać stanu | Wybierz „Instrukcja awaryjna”.",
        ])
        #expect(!c.mode.enabled)
    }

    @Test(arguments: [
        (PowerSnapshot(onBattery: true, batteryPercent: 80, thermalLevel: 3),
         HelperState.EnableBlocker.guardTrip(.overheated), "Mac jest za gorący | Poczekaj, aż ostygnie."),
        (PowerSnapshot(onBattery: true, batteryPercent: 80, batteryTemperatureC: 46),
         .guardTrip(.batteryHot(limitCelsius: 45)), "Bateria jest za gorąca | Poczekaj, aż ostygnie."),
        (PowerSnapshot(onBattery: false, batteryPercent: 80, batteryWarning: true),
         .guardTrip(.batteryCritical), "Poziom baterii jest krytyczny | Podłącz zasilacz."),
        (PowerSnapshot(onBattery: true, batteryPercent: 50, timeToEmptyMinutes: 20),
         .guardTrip(.batteryTimeLow(limitMinutes: 30)), "Zostało mniej niż 30 min baterii | Podłącz zasilacz."),
        // A blocker of a later version: still blocks, and points to the guide.
        (PowerSnapshot(onBattery: true, batteryPercent: 80), .unknown,
         "Tryb bez uśpienia jest niedostępny | Wybierz „Instrukcja awaryjna”."),
    ])
    func blockerClasses(_ example: (PowerSnapshot, HelperState.EnableBlocker, String)) {
        let c = F.pl.content(F.normal(example.0, blocker: example.1))
        #expect(c.header.rows.map(\.summary) == ["exclamationmark.triangle.fill | \(example.2)"])
        #expect(c.icon.badge == .none)
    }

    @Test func batteryRowFollowsThePower() {
        #expect(F.pl.content(F.normal(F.adapter)).header.rows.map(\.summary)
                == ["battery.100percent.bolt | Zasilacz · bateria 100 %"])
        #expect(F.pl.content(F.noSleep(F.adapter)).header.rows.map(\.summary)
                == ["battery.100percent.bolt | Zasilacz · bateria 100 %"])
        #expect(F.pl.content(F.normal(PowerSnapshot(onBattery: false))).header.rows.isEmpty)
        #expect(F.pl.content(F.normal(F.battery(45))).header.rows.map(\.symbol) == ["battery.50percent"])
        #expect(F.pl.content(F.normal(F.battery(22, tte: nil))).header.rows.map(\.symbol) == ["battery.25percent"])
        #expect(F.pl.content(F.normal(F.battery(97))).header.rows.map(\.symbol) == ["battery.100percent"])
        #expect(plain(F.pl.content(F.normal(F.adapter)).header.spoken)?.hasSuffix("Zasilacz, bateria 100 procent.") == true)
    }

    @Test func temperatureRowInNoSleep() {
        let warm = F.pl.content(F.noSleep(PowerSnapshot(onBattery: true, batteryPercent: 82, timeToEmptyMinutes: 300,
                                                     batteryTemperatureC: 41)))
        #expect(warm.header.rows.map(\.title) == ["Mac się nagrzewa", "Bateria 82\u{00A0}%"])
        #expect(warm.header.rows[0].detail == "Przy dalszym wzroście temperatury tryb bez uśpienia się zakończy.")
        let heavy = F.pl.content(F.noSleep(PowerSnapshot(onBattery: false, batteryPercent: 100, thermalLevel: 2)))
        #expect(heavy.header.rows.first?.symbol == "thermometer.high")
        #expect(F.pl.content(F.normal(PowerSnapshot(onBattery: true, batteryPercent: 82, batteryTemperatureC: 41)))
            .header.rows.map(\.title) == ["Bateria 82\u{00A0}%"])
    }

    @Test func noticeKindsAndUnknownTime() {
        let restart = F.pl.content(F.normal(notice: .systemRestarted))
        #expect(restart.header.rows.map(\.summary) == ["info.circle | Zakończono: restart systemu", "battery.75percent | Bateria 82 %"])
        #expect(restart.header.rows[0].style == .info)
        #expect(restart.statusDescription == "Doppio – tryb bez uśpienia zakończony (restart systemu)")
        let crash = F.pl.content(F.normal(notice: .helperCrashed),
                              noticeAt: F.date(14, 9, 2))
        #expect(crash.header.rows.map(\.summary) == ["exclamationmark.triangle.fill | Zakończono o 09:02: awaria pomocnika"])
        let unknown = F.pl.content(F.normal(notice: .unknown))
        #expect(unknown.header.rows.map(\.summary) == ["info.circle | Zakończono: nieznana przyczyna", "battery.75percent | Bateria 82 %"])
    }

    @Test func noticeWithAnotherBlockerShowsBoth() {
        let c = F.pl.content(F.normal(PowerSnapshot(onBattery: true, batteryPercent: 80, thermalLevel: 3),
                                   notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
                                   blocker: .guardTrip(.overheated)),
                          noticeAt: F.date(14, 14, 31))
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Zakończono o 14:31: bateria 19 %",
            "exclamationmark.triangle.fill | Mac jest za gorący | Poczekaj, aż ostygnie.",
        ])
        let heat = F.pl.content(F.normal(PowerSnapshot(onBattery: true, batteryPercent: 80, thermalLevel: 3),
                                      notice: .guardTrip(.overheated), blocker: .guardTrip(.overheated)),
                             noticeAt: F.date(14, 14, 31))
        #expect(heat.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Zakończono o 14:31: Mac za gorący | Poczekaj, aż Mac ostygnie, aby włączyć ponownie.",
        ])
    }

    @Test func busyCommandsDisableAndSayTheyWait() {
        let started = F.now.addingTimeInterval(-0.5)
        let quick = F.pl.content(F.noSleep(until: F.date(14, 18, 50)), busySince: started)
        #expect(!quick.mode.enabled)
        #expect(quick.submenu.presets.allSatisfy { !$0.enabled })
        #expect(!quick.submenu.extend.enabled && !quick.submenu.noLimit.enabled && !quick.submenu.custom.enabled)
        #expect(!quick.header.rows.map(\.title).contains("Oczekiwanie na pomocnika…"))
        let slow = F.pl.content(F.normal(), busySince: F.now.addingTimeInterval(-2))
        #expect(slow.header.rows.last?.title == "Oczekiwanie na pomocnika…")
        #expect(slow.header.rows.last?.spinner == true)
        #expect(!slow.mode.enabled)
        #expect(slow.quit.subtitle == "Wyłączy tryb bez uśpienia")
        #expect(slow.recoveryGuide.enabled && slow.quit.enabled)
    }

    /// After the 10 s limit the menu is free again, yet the helper may still turn the mode on: until the answer
    /// comes, quitting ends the mode first and "Zakończ Doppio" says so.
    @Test func quittingEndsTheModeWhileACommandIsUnanswered() {
        let unanswered = F.pl.content(F.normal(), awaitingReply: true)
        #expect(unanswered.quit.subtitle == "Wyłączy tryb bez uśpienia")
        #expect(unanswered.mode.enabled)
        #expect(!unanswered.header.rows.map(\.title).contains("Oczekiwanie na pomocnika…"))
        func ends(_ state: HelperState?, busySince: Date? = nil, awaitingReply: Bool = false) -> Bool {
            MenuInput(state: state, link: .ready, busySince: busySince, awaitingReply: awaitingReply, now: F.now,
                      text: F.pl).endsModeOnQuit
        }
        #expect(!ends(F.normal()))
        #expect(ends(F.noSleep()))
        #expect(ends(F.normal(), awaitingReply: true))
        #expect(ends(F.normal(), busySince: F.now))
        #expect(!ends(nil))
    }

    @Test func demoMarker() {
        let c = F.pl.content(F.normal(), demo: true)
        #expect(c.statusDescription == "Doppio (demo) – tryb normalny")
        #expect(c.header.rows.last?.summary == "info.circle | Tryb demonstracyjny: ustawienia Maca bez zmian.")
        #expect(c.header.spoken.hasSuffix("Tryb demonstracyjny: ustawienia Maca bez zmian."))
    }

    @Test func expiredLimitRow() {
        let ended = F.date(14, 14, 50)
        let c = F.pl.content(F.normal(), limitEndedAt: ended)
        #expect(c.header.rows.map(\.summary) == ["info.circle | Limit minął o 14:50", "battery.75percent | Bateria 82 %"])
        #expect(c.icon.badge == .none)
        // A notice takes its place; 12 hours later it is gone; "Bez uśpienia" never shows it.
        let notice = F.pl.content(F.normal(notice: .systemRestarted), limitEndedAt: ended)
        #expect(!notice.header.rows.map(\.title).contains("Limit minął o 14:50"))
        let late = F.pl.content(F.normal(), limitEndedAt: ended, now: ended.addingTimeInterval(12 * 3600 + 60))
        #expect(!late.header.rows.map(\.title).contains("Limit minął o 14:50"))
        #expect(F.pl.content(F.noSleep(), limitEndedAt: ended).header.rows.count == 1)
    }

    @Test func unreadNoticeShowsTheDotOnlyWithANotice() {
        #expect(F.pl.content(F.normal(), unread: true).icon.badge == .none)
        #expect(F.pl.content(F.normal(notice: .systemRestarted), unread: true).icon.badge == .notice)
        // "!" wins over the dot.
        #expect(F.pl.content(F.normal(notice: .systemRestarted, foreignFlag: true, blocker: .foreignFlag), unread: true)
            .icon.badge == .alert)
    }
}
