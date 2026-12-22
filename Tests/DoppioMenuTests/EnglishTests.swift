import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// The English goldens for the menu's states, formatted for the United States.
@Suite struct EnglishHeaderTests {
    typealias F = Fixture

    @Test func off() {
        let c = F.en.content(F.normal())
        #expect(c.statusDescription == "Doppio – Stay Awake is off")
        #expect(c.statusAccessibilityLabel == "Doppio – Stay Awake is off")
        #expect(c.header.title == "Stay Awake is off")
        #expect(c.header.lines == ["Your Mac sleeps when you close the lid."])
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Battery 82%"])
        #expect(c.header.spoken == "Stay Awake is off. Your Mac sleeps when you close the lid. Battery 82%.")
        #expect(c.mode.title == "Turn On Stay Awake")
        #expect(c.limit.title == "Turn On with Time Limit")
        #expect(c.quit.title == "Quit Doppio")
        #expect(c.quit.subtitle == nil)
        #expect(c.recoveryGuide.title == "Recovery Guide")
    }

    @Test func onWithoutALimit() {
        let c = F.en.content(F.noSleep())
        #expect(c.statusDescription == "Doppio – Stay Awake, no time limit")
        #expect(c.statusAccessibilityLabel == "Doppio – Stay Awake is on, no time limit")
        #expect(c.header.title == "Stay Awake, no time limit")
        #expect(c.header.lines == ["Your Mac stays awake with the lid closed."])
        #expect(c.header.spoken == "Stay Awake is on, no time limit. Your Mac stays awake with the lid closed. "
                + "Battery 82%. Stay Awake ends below 20%.")
        #expect(c.mode.title == "Turn Off Stay Awake")
        #expect(c.limit.title == "Change Time Limit")
        #expect(c.quit.subtitle == "Also turns off Stay Awake")
        #expect(c.submenu.noLimit.title == "No Time Limit")
        #expect(c.submenu.noLimit.checked)
    }

    @Test func onUntilToday() {
        let c = F.en.content(F.noSleep(until: F.date(14, 18, 50), F.battery(64, tte: 600)))
        #expect(plain(c.statusDescription) == "Doppio – Stay Awake until 6:50 PM")
        #expect(plain(c.statusAccessibilityLabel) == "Doppio – Stay Awake is on until 6:50 PM")
        #expect(c.header.title == "Stay Awake until 6:50\u{202F}PM")
        #expect(c.header.lines == ["3\u{00A0}hr\u{00A0}42\u{00A0}min remaining", "Your Mac stays awake with the lid closed."])
        #expect(c.header.rows.map(\.summary) == ["battery.75percent | Battery 64% | Stay Awake ends below 20%."])
        #expect(plain(c.header.spoken) == "Stay Awake is on until 6:50 PM. 3 hours, 42 minutes remaining. "
                + "Your Mac stays awake with the lid closed. Battery 64%. Stay Awake ends below 20%.")
    }

    @Test func onUntilLater() {
        let c = F.en.content(F.noSleep(until: F.date(17, 9, 5)))
        #expect(plain(c.header.title) == "Stay Awake until Thu, Dec 17 at 9:05 AM")
        #expect(plain(c.header.spoken)?.hasPrefix("Stay Awake is on until Thursday, December 17 at 9:05 AM. ") == true)
        #expect(plain(c.statusAccessibilityLabel) == "Doppio – Stay Awake is on until Thursday, December 17 at 9:05 AM")
    }

    @Test func linkProblems() {
        let expected: [(LinkProblem, String, String, [String], [String])] = [
            (.notRunning, "helper isn’t running", "Doppio helper isn’t running",
             ["Your Mac might not sleep.", "Choose Recovery Guide below."], ["arrow.clockwise | Reconnecting…"]),
            (.notResponding, "helper isn’t responding", "Doppio helper isn’t responding",
             ["Your Mac might not sleep.", "Choose Recovery Guide below."], ["hourglass | Waiting for a response…"]),
            (.otherVersion, "helper version doesn’t match", "Doppio helper version doesn’t match",
             ["Your Mac might not sleep.", "Reinstall Doppio.", "Choose Recovery Guide below."], []),
            (.unreadable, "unreadable response from the helper", "Unreadable response from the helper",
             ["Your Mac might not sleep.", "Choose Recovery Guide below."], []),
        ]
        for (problem, status, title, lines, rows) in expected {
            let c = F.en.content(nil, link: .problem(problem))
            #expect(c.statusDescription == "Doppio – \(status)")
            #expect(c.header.title == title)
            #expect(c.header.lines == lines)
            #expect(c.header.rows.map(\.summary) == rows)
            #expect(c.copyCommand.title == "Copy Recovery Command")
            #expect(!c.copyCommand.hidden)
        }
        let connecting = F.en.content(nil, link: .connecting)
        #expect(connecting.statusDescription == "Doppio – connecting to the helper")
        #expect(connecting.header.title == "Connecting to the helper…")
        #expect(connecting.header.lines == ["Checking whether your Mac will sleep…"])
    }

    @Test func anotherAppTurnedOffSleep() {
        let c = F.en.content(F.normal(foreignFlag: true, blocker: .foreignFlag))
        #expect(c.statusDescription == "Doppio – another app turned off sleep")
        #expect(c.header.title == "Another app turned off sleep")
        #expect(c.header.lines == ["Your Mac stays awake with the lid closed."])
        #expect(c.restoreSleep.title == "Restore Sleep")
        #expect(!c.restoreSleep.hidden)
    }

    @Test func noControl() {
        let c = F.en.content(F.normal(flagControlOK: false))
        #expect(c.statusDescription == "Doppio – can’t control sleep")
        #expect(c.header.lines == ["Your Mac might not sleep."])
        #expect(c.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Doppio can’t control sleep | Sleep might stay off. Use the recovery command.",
        ])
    }

    @Test func rowsWhileOn() {
        let first = F.en.content(F.noSleep(until: F.date(14, 18, 50), F.battery(45, tte: 166)))
        #expect(plain(first.header.rows.map(\.summary)) == [
            "exclamationmark.triangle.fill | Battery ends Stay Awake around 4:40 PM | Battery 45%. Connect to power.",
        ])
        let soon = F.en.content(F.noSleep(until: F.date(14, 18, 50), F.battery(21, tte: 40)))
        #expect(soon.header.rows.map(\.summary) == [
            "exclamationmark.triangle.fill | Battery ends Stay Awake soon | Battery 21%. Connect to power.",
        ])
        let adapter = F.en.content(F.noSleep(until: F.date(14, 18, 50), F.adapter))
        #expect(adapter.header.rows.map(\.summary) == ["battery.100percent.bolt | Power adapter · battery 100%"])
        #expect(adapter.header.spoken.hasSuffix("Power adapter, battery 100%."))
        let hot = F.en.content(F.noSleep(PowerSnapshot(onBattery: false, batteryPercent: 100, thermalLevel: 2)))
        #expect(hot.header.rows.map(\.summary).first
                == "thermometer.high | Your Mac is getting hot | If it gets hotter, Stay Awake ends.")
    }

    @Test func rowsThatComeAndGo() {
        let busy = F.en.content(F.noSleep(), busySince: F.now.addingTimeInterval(-3))
        #expect(busy.header.rows.map(\.summary).last == "hourglass | Waiting for the helper…")
        let demo = F.en.content(F.normal(), demo: true)
        #expect(demo.statusDescription == "Doppio (demo) – Stay Awake is off")
        #expect(demo.header.rows.map(\.summary).last == "info.circle | Demo mode: no changes to your Mac.")
        let ended = F.en.content(F.normal(), limitEndedAt: F.date(14, 14, 50))
        #expect(plain(ended.header.rows.map(\.summary)) == ["info.circle | Time limit ended at 2:50 PM",
                                                            "battery.75percent | Battery 82%"])
    }

    @Test func submenu() {
        let off = F.en.content(F.normal()).submenu
        #expect(off.presets.map(\.title) == ["For 1 Hour", "For 2 Hours", "For 4 Hours"])
        #expect(plain(off.presets.map { $0.badge ?? "" }) == ["until 4:08 PM", "until 5:08 PM", "until 7:08 PM"])
        #expect(plain(off.presets.map { $0.accessibilityLabel ?? "" }) == [
            "Turn on Stay Awake for 1 hour, until 4:08 PM",
            "Turn on Stay Awake for 2 hours, until 5:08 PM",
            "Turn on Stay Awake for 4 hours, until 7:08 PM",
        ])
        #expect(off.custom.title == "Until a Specific Time…")
        let late = F.en.content(F.normal(), now: F.date(14, 22, 30)).submenu
        #expect(plain(late.presets.map { $0.badge ?? "" }) == ["until 11:30 PM", "until 12:30 AM tomorrow",
                                                               "until 2:30 AM tomorrow"])
        let on = F.en.content(F.noSleep(until: F.date(14, 18, 50))).submenu
        #expect(on.extend.title == "Extend by 1 Hour")
        #expect(plain(on.extend.badge) == "until 7:50 PM")
        #expect(plain(on.extend.accessibilityLabel) == "Extend by 1 hour, until 7:50 PM")
        #expect(plain(on.presets[1].accessibilityLabel) == "Change time limit to 2 hours, until 5:08 PM")
    }
}

/// What ended Stay Awake: the notice row, its remedy, the status and the announcement.
@Suite struct EnglishNoticeTests {
    typealias F = Fixture

    static let reasons: [(HelperState.Notice, String)] = [
        (.guardTrip(.batteryLow(percent: 19, limitPercent: 20)), "battery at\u{00A0}19%"),
        (.guardTrip(.batteryTimeLow(limitMinutes: 30)), "less than 30\u{00A0}min of battery remaining"),
        (.guardTrip(.batteryCritical), "battery critically low"),
        (.guardTrip(.overheated), "Mac too hot"),
        (.guardTrip(.batteryHot(limitCelsius: 45)), "battery too hot"),
        (.helperCrashed, "helper quit unexpectedly"),
        (.systemRestarted, "Mac restarted"),
        (.appGone, "Doppio stopped running"),
        (.helperStopped, "helper stopped"),
        (.restoredByAnotherProgram, "another app restored sleep"),
        (.unknown, "reason unknown"),
    ]

    @Test func reasons() {
        for (notice, reason) in Self.reasons {
            #expect(F.en.noticeReason(notice).shown == reason)
            let c = F.en.content(F.normal(notice: notice))
            #expect(c.statusDescription == "Doppio – Stay Awake ended: \(reason)")
            #expect(c.header.rows.first?.title == "Ended: \(reason)")
            #expect(c.hideNotice.title == "Clear Notice")
        }
    }

    @Test func rowWithTheTimeAndTheRemedy() {
        let c = F.en.content(F.normal(F.battery(19), notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
                                      blocker: .batteryBelowEnable(percent: 19, requiredPercent: 25)),
                             noticeAt: F.date(14, 14, 31))
        #expect(plain(c.statusDescription) == "Doppio – Stay Awake ended at 2:31 PM: battery at 19%")
        #expect(plain(c.header.rows.map(\.summary)) == [
            "exclamationmark.triangle.fill | Ended at 2:31 PM: battery at 19% | Connect to power to turn Stay Awake back on.",
        ])
        #expect(plain(c.header.spoken) == "Stay Awake is off. Your Mac sleeps when you close the lid. "
                + "Ended at 2:31 PM: battery at 19%. Connect to power to turn Stay Awake back on.")
        let heat = F.en.content(F.normal(notice: .guardTrip(.overheated), blocker: .guardTrip(.overheated)))
        #expect(heat.header.rows.map(\.detail) == ["Let your Mac cool down to turn Stay Awake back on."])
        let batteryHeat = F.en.content(F.normal(notice: .guardTrip(.batteryHot(limitCelsius: 45)),
                                                blocker: .guardTrip(.batteryHot(limitCelsius: 45))))
        #expect(batteryHeat.header.rows.map(\.detail) == ["Let the battery cool down to turn Stay Awake back on."])
    }

    /// The low-time reason is spoken with the unit in full.
    @Test func spokenReason() {
        let lowTime = F.en.content(F.normal(notice: .guardTrip(.batteryTimeLow(limitMinutes: 30))))
        #expect(lowTime.statusAccessibilityLabel == "Doppio – Stay Awake ended: less than 30 minutes of battery remaining")
        #expect(lowTime.header.spoken.contains("Ended: less than 30 minutes of battery remaining."))
    }

    @Test func announcements() {
        #expect(F.en.noticeAnnouncement(.guardTrip(.batteryLow(percent: 19, limitPercent: 20)))
                == "Stay Awake ended: battery at\u{00A0}19%.")
        #expect(F.en.noticeAnnouncement(.guardTrip(.batteryTimeLow(limitMinutes: 30)))
                == "Stay Awake ended: less than 30 minutes of battery remaining.")
        #expect(F.en.noticeAnnouncement(.helperCrashed) == "Stay Awake ended: helper quit unexpectedly.")
        #expect(F.en.noticeAnnouncement(.restoredByAnotherProgram) == "Stay Awake ended: another app restored sleep.")
    }
}

/// What blocks Stay Awake: the header row, the alert's sentence and its remedy.
@Suite struct EnglishBlockerTests {
    typealias F = Fixture

    static let examples: [(HelperState.EnableBlocker, (String, String)?, String)] = [
        (.batteryBelowEnable(percent: 22, requiredPercent: 25),
         ("Battery 22%: Stay Awake needs 25%", "Connect to power or charge the battery."),
         "The battery is at 22%. Stay Awake needs at least 25%. Connect to power or charge the battery."),
        (.guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
         ("Battery 19%: Stay Awake needs 25%", "Connect to power or charge the battery."),
         "Stay Awake isn’t available: battery at 19%. Connect to power or charge the battery."),
        (.guardTrip(.batteryTimeLow(limitMinutes: 30)), ("Less than 30 min of battery remaining", "Connect to power."),
         "Stay Awake isn’t available: less than 30 min of battery remaining. Connect to power."),
        (.guardTrip(.batteryCritical), ("The battery is critically low", "Connect to power."),
         "Stay Awake isn’t available: battery critically low. Connect to power."),
        (.guardTrip(.batteryHot(limitCelsius: 45)), ("The battery is too hot", "Let it cool down."),
         "Stay Awake isn’t available: battery too hot. Let the battery cool down."),
        (.guardTrip(.overheated), ("Your Mac is too hot", "Let it cool down."),
         "Stay Awake isn’t available: Mac too hot. Let your Mac cool down."),
        (.foreignFlag, nil, "Another app turned off sleep. Choose Restore Sleep in the Doppio menu."),
        (.cannotSaveState, ("Doppio helper can’t save its state", "Choose Recovery Guide below."),
         "Doppio helper can’t save its state. See the Recovery Guide."),
        (.noFlagControl, ("Doppio can’t control sleep", "Choose Recovery Guide below."),
         "Doppio can’t control sleep. See the Recovery Guide."),
        (.unknown, ("Stay Awake isn’t available", "Choose Recovery Guide below."), "Doppio helper refused the request."),
    ]

    @Test func rowsAndRefusals() throws {
        for (blocker, row, refusal) in Self.examples {
            let shown = F.en.blockerRow(blocker)
            #expect(plain(shown?.title.shown) == row?.0, "\(blocker)")
            #expect(plain(shown?.detail.shown) == row?.1, "\(blocker)")
            let reply = HelperReply(outcome: .refused, refusal: .blocked(blocker), state: F.normal(blocker: blocker))
            let alert = try #require(F.en.alert(.enable, .reply(reply)))
            #expect(alert.title == "Can’t Turn On Stay Awake")
            #expect(plain(alert.text) == refusal, "\(blocker)")
        }
    }

    /// The low-time row is spoken with the unit in full.
    @Test func spokenRow() {
        let c = F.en.content(F.normal(blocker: .guardTrip(.batteryTimeLow(limitMinutes: 30))))
        #expect(c.header.spoken.contains("Less than 30 minutes of battery remaining. Connect to power."))
    }
}

@Suite struct EnglishAlertTests {
    typealias F = Fixture

    func refused(_ refusal: HelperReply.Refusal?, _ state: HelperState = Fixture.normal()) -> CommandRunner.Result {
        .reply(HelperReply(outcome: .refused, refusal: refusal, state: state))
    }

    @Test func titles() {
        let titles = CommandKind.allCases.map { F.en.alert($0, .noAnswer)?.title }
        #expect(titles == ["Can’t Turn On Stay Awake", "Can’t Change Time Limit", "Can’t Turn Off Stay Awake",
                           "Can’t Clear Notice", "Can’t Restore Sleep"])
    }

    @Test func refusals() throws {
        let restore = try #require(F.en.alert(.restoreForeignFlag, refused(.restoreFailed)))
        #expect(restore.text == "Sleep might still be off. See the Recovery Guide.")
        #expect(restore.offersGuide)
        #expect(try #require(F.en.alert(.restoreForeignFlag, refused(.notInNormalMode, F.noSleep()))).text
                == "Turn off Stay Awake first.")
        #expect(try #require(F.en.alert(.enable, refused(.limitTooShort(minimumMinutes: 1)))).text
                == "Choose a time limit of at least 1 minute.")
        #expect(try #require(F.en.alert(.enable, refused(.limitTooShort(minimumMinutes: 2)))).text
                == "Choose a time limit of at least 2 minutes.")
        for refusal in [nil, HelperReply.Refusal.blocked(.unknown)] {
            let alert = try #require(F.en.alert(.enable, refused(refusal)))
            #expect(alert.text == "Doppio helper refused the request.")
            #expect(!alert.offersGuide)
        }
    }

    @Test func noAnswerAndConflict() throws {
        let noAnswer = try #require(F.en.alert(.disable, .noAnswer))
        #expect(noAnswer.text == "Doppio helper isn’t responding. See the Recovery Guide.")
        #expect(noAnswer.offersGuide)
        let conflict = try #require(F.en.alert(.changeLimit, .reply(HelperReply(outcome: .conflict, state: F.noSleep()))))
        #expect(conflict.text == "The status changed at the same moment. Try again.")
        #expect(!conflict.offersGuide)
        #expect(F.en.ok == "OK")
        #expect(F.en.recoveryGuide == "Recovery Guide")
    }
}

@Suite struct EnglishAnnouncementTests {
    typealias F = Fixture

    @Test func afterACommand() {
        let now = F.now
        #expect(plain(F.en.announcement(.enable, state: F.noSleep(until: F.date(14, 18, 50)), now: now))
                == "Stay Awake is on until 6:50 PM.")
        #expect(F.en.announcement(.enable, state: F.noSleep(), now: now) == "Stay Awake is on, no time limit.")
        #expect(plain(F.en.announcement(.changeLimit, state: F.noSleep(until: F.date(15, 7, 30)), now: now))
                == "Stay Awake is on until 7:30 AM tomorrow.")
        #expect(F.en.announcement(.changeLimit, state: F.noSleep(), now: now) == "Stay Awake is on, no time limit.")
        #expect(F.en.announcement(.disable, state: F.normal(), now: now) == "Stay Awake is off.")
        #expect(F.en.announcement(.dismissNotice, state: F.normal(), now: now) == "Notice cleared.")
        #expect(F.en.announcement(.restoreForeignFlag, state: F.normal(), now: now) == "Sleep restored.")
        #expect(F.en.copiedAnnouncement(MenuText.recoveryCommand) == "Recovery command copied.")
        #expect(F.en.copiedAnnouncement("make install") == "Command copied.")
        #expect(F.pl.copiedAnnouncement(MenuText.recoveryCommand) == "Skopiowano polecenie awaryjne.")
        #expect(F.pl.copiedAnnouncement("make install") == "Skopiowano polecenie.")
    }

    @Test func linkProblems() {
        #expect(F.en.linkAnnouncement(.notRunning) == "Doppio helper isn’t running.")
        #expect(F.en.linkAnnouncement(.unreadable) == "Unreadable response from the helper.")
    }

    /// The session announces in its own language.
    @Test func session() {
        var session = HelperSession(startedAt: F.now, text: F.en)
        _ = session.setLink(.ready, now: F.now)
        _ = session.receive(F.noSleep(), now: F.now)
        let ended = session.receive(F.normal(notice: .helperCrashed), now: F.now.addingTimeInterval(60))
        #expect(ended.announcements == [.init("Stay Awake ended: helper quit unexpectedly.", high: true)])
        let outcome = session.finished(.dismissNotice, .reply(HelperReply(outcome: .ok, state: F.normal())),
                                       now: F.now.addingTimeInterval(61))
        #expect(outcome.effects.announcements == [.init("Notice cleared.")])
    }
}

/// The windows and the hidden main menu.
@Suite struct EnglishWindowTests {
    typealias F = Fixture

    @Test func limitWindow() {
        #expect(F.en.limitWindowTitle(noSleep: false) == "Turn On with Time Limit")
        #expect(F.en.limitWindowTitle(noSleep: true) == "Change Time Limit")
        #expect(F.en.limitWindowCommit(noSleep: false) == "Turn On")
        #expect(F.en.limitWindowCommit(noSleep: true) == "Change")
        #expect(F.en.limitWindowFieldLabel == "End time")
        #expect(F.en.cancel == "Cancel")
        #expect(F.en.currentLimit(nil, now: F.now) == "Currently no time limit")
        #expect(plain(F.en.currentLimit(F.date(14, 18, 50), now: F.now)) == "Currently until 6:50 PM")
        // The dial's centre, its VoiceOver value and its help.
        #expect(F.en.dialDay(target: F.date(14, 18, 50), now: F.now) == "Today")
        #expect(F.en.dialDay(target: F.date(15, 7, 30), now: F.now) == "Tomorrow")
        #expect(F.en.dialDayCaption(target: F.date(15, 7, 30), now: F.now) == "TOMORROW")
        #expect(plain(F.en.dialCountdown(target: F.date(14, 18, 50), now: F.now)) == "in 3 hr 42 min")
        #expect(F.en.dialCountdownPhrase(target: F.date(14, 18, 50), now: F.now).spoken == "in 3 hours, 42 minutes")
        #expect(plain(F.en.spokenDialValue(target: F.date(15, 7, 30), now: F.now)) == "7:30 AM, Tomorrow, in 16 hours, 22 minutes")
        #expect(F.en.dialHelp == "Drag the handle, scroll, or type a time. "
                + "The arrow keys change it by 5\u{00A0}minutes, or by 1\u{00A0}hour with Shift.")
    }

    @Test func recoveryAndMainMenu() {
        #expect(F.en.guideMissing
                == "The Recovery Guide is missing from the app. To restore sleep, run this in Terminal: sudo pmset -a disablesleep 0")
        // The guide window: the label above the other sections, the Terminal button, a copy button before and after.
        #expect([F.en.otherSituations, F.en.openTerminal, F.en.copy, F.en.copied]
                == ["Other situations", "Open Terminal", "Copy", "Copied"])
        #expect(F.en.copyLabel("make install") == "Copy command: make install")
        #expect([F.en.fileMenu, F.en.close, F.en.editMenu, F.en.copy, F.en.selectAll, F.en.quit]
                == ["File", "Close", "Edit", "Copy", "Select All", "Quit Doppio"])
        #expect([F.pl.fileMenu, F.pl.close, F.pl.editMenu, F.pl.copy, F.pl.selectAll, F.pl.quit]
                == ["Plik", "Zamknij", "Edycja", "Kopiuj", "Zaznacz wszystko", "Zakończ Doppio"])
    }

    /// Polish keeps one text for the tooltip and VoiceOver.
    @Test func polishStatusLabelIsTheTooltip() {
        for state in [F.normal(), F.noSleep(), F.noSleep(until: F.date(17, 9, 5)),
                      F.normal(notice: .guardTrip(.batteryTimeLow(limitMinutes: 30)))] {
            let c = F.pl.content(state)
            #expect(c.statusAccessibilityLabel == c.statusDescription)
        }
    }
}
