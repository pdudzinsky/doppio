import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// The helper's engine as a client, without XPC, queues or timers: every call is answered at once.
private final class EngineClient: HelperClient {
    var onState: ((HelperState) -> Void)?
    var onLink: ((HelperLink) -> Void)?
    let engine: HelperEngine
    /// What the connection comes to.
    var link = HelperLink.ready
    /// Runs before each change reaches the helper: something else may be faster.
    var before: (() -> Void)?
    /// The helper takes no change and never answers.
    var silent = false
    private(set) var limits: [TimeInterval?] = []
    private(set) var stops = 0

    init(engine: HelperEngine) { self.engine = engine }

    func start() {
        onLink?(link)
        if link == .ready { onState?(engine.state) }
    }

    func stop() { stops += 1 }

    func setNoSleep(baseVersion: Int, duration: TimeInterval?, completion: @escaping (HelperReply?) -> Void) {
        limits.append(duration)
        before?()
        guard !silent else { return }
        let reply = engine.setNoSleep(baseVersion: baseVersion, duration: duration)
        onState?(reply.state)
        completion(reply)
    }

    func setNormal(completion: @escaping (HelperReply?) -> Void) { Issue.record("no command turns the mode off itself") }
    func restoreForeignFlag(completion: @escaping (HelperReply?) -> Void) { Issue.record("not a command") }
}

private final class Memory: MovedEndStoring {
    var movedEnd: MovedEnd?
}

/// A MacBook in memory, with its lid closed at 15:08 and the menu bar app out of the picture.
private final class TestMac {
    let time = ManualTime()
    let flag = MemoryFlag()
    let power = FixedPower(PowerSnapshot(onBattery: true, batteryPercent: 82, lidClosed: true, clamshellCausesSleep: true))
    let sleeper = RecordingSleeper()
    let memory = Memory()
    let engine: HelperEngine

    /// Stay Awake on for `limit` (nil: no time limit), or off.
    init(_ stayAwake: StayAwake = .on(nil)) {
        engine = HelperEngine(flag: flag, power: power, sleeper: sleeper, store: MemoryStore(), bootSessionUUID: "b",
                              now: { [time] in time.now })
        engine.pause = { _ in }
        engine.start()
        if case .on(let limit) = stayAwake { turnOn(limit) }
    }

    enum StayAwake { case off, on(TimeInterval?) }

    func turnOn(_ limit: TimeInterval?) {
        _ = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: limit)
    }

    func lid(closed: Bool, causesSleep: Bool) {
        power.current.lidClosed = closed
        power.current.clamshellCausesSleep = causesSleep
    }

    /// Later by `seconds`, with the helper's timer.
    func wait(_ seconds: TimeInterval) {
        time.advance(seconds)
        engine.tick()
    }

    /// Runs a command to its answer; nil when there is none yet. `at`: the time after `sleep`.
    func run(_ command: TerminalCommand, at clock: String? = nil, locale: String = "pl_PL",
             _ prepare: (EngineClient) -> Void = { _ in }) -> (answer: TerminalAnswer?, client: EngineClient) {
        let client = EngineClient(engine: engine)
        prepare(client)
        answers = []
        TerminalRun(command, at: clock.flatMap(ClockTime.init), client: client, memory: memory,
                    locale: Locale(identifier: locale),
                    calendar: Fixture.calendar(locale),
                    lid: { [power] in (power.current.lidClosed, power.current.clamshellCausesSleep) },
                    clock: { [time] in time.now }, delay: { [time] in time.delay($0, $1) },
                    finish: { [self] in answers.append($0) }).start()
        return (answers.first, client)
    }

    private(set) var answers: [TerminalAnswer] = []
}

@Suite struct TerminalCommandTests {
    // MARK: Arguments

    @Test func argumentsThatOpenTheApp() {
        for arguments in [[], ["--mock-helper"], ["--snapshot", "build/snapshots/en", "-AppleLanguages", "(en)"],
                          ["-psn_0_12345"], ["-NSDocumentRevisionsDebugMode", "YES"]] {
            #expect(TerminalCommand.request(arguments) == .app, "\(arguments)")
        }
    }

    @Test func argumentsThatNeverOpenTheApp() {
        #expect(TerminalCommand.request(["sleep"]) == .command(.sleep))
        #expect(TerminalCommand.request(["cancel"]) == .command(.cancel))
        #expect(TerminalCommand.request(["status"]) == .command(.status))
        for arguments in [["help"], ["--help"], ["-h"]] { #expect(TerminalCommand.request(arguments) == .help) }
        for arguments in [["slep"], ["Sleep"], [""], ["off"], ["on"], ["sleep", "now"], ["sleep", "--force"]] {
            #expect(TerminalCommand.request(arguments) == .misuse, "\(arguments)")
        }
    }

    @Test func onlySleepTakesATime() {
        for (text, minuteOfDay) in [("23:30", 1410), ("07:05", 425), ("7:05", 425), ("00:00", 0), ("23:59", 1439)] {
            #expect(TerminalCommand.request(["sleep", text]) == .command(.sleep, at: ClockTime(minuteOfDay: minuteOfDay)))
        }
        for text in ["24:00", "23:60", "23.30", "2330", "23", "23:3", "23:300", "123:30", "-1:30", "+1:30", "11:30 PM",
                     "11:30PM", " 23:30", "23:30 ", "23:30\n", "23:30:00", ":30", "٢٣:٣٠", ""] {
            #expect(TerminalCommand.request(["sleep", text]) == .misuse, "\(text)")
        }
        for arguments in [["cancel", "23:30"], ["status", "23:30"], ["23:30"], ["sleep", "23:30", "23:30"],
                          ["sleep", "at", "23:30"]] {
            #expect(TerminalCommand.request(arguments) == .misuse, "\(arguments)")
        }
    }

    @Test func theUsageNamesEveryCommand() {
        for command in TerminalCommand.allCases {
            #expect(TerminalCommand.usage.contains("\n  \(command.rawValue) "), "\(command)")
        }
        #expect(TerminalCommand.usage.contains("\n  sleep HH:MM "))
    }

    /// Scripts go by it. No other code can be zero: two equal ones do not compile.
    @Test func aCommandThatDidItsJobExitsWithZero() {
        #expect(TerminalAnswer.Code.done.rawValue == 0)
    }

    // MARK: sleep

    @Test func sleepPutsAClosedMacToSleepInTwoMinutes() {
        let mac = TestMac()
        let (answer, client) = mac.run(.sleep)
        #expect(answer == TerminalAnswer("Stay Awake ends at 15:10, in 2 minutes. This Mac then goes to sleep.", .done))
        #expect(client.limits == [120])
        #expect(client.stops == 1)
        // The answer gets away first: the mode stays on until its end.
        mac.wait(119)
        #expect(mac.engine.state.mode == .noSleep)
        #expect(mac.sleeper.calls == 0)
        mac.wait(1)
        #expect(mac.engine.state.mode == .normal)
        #expect(!mac.flag.value)
        #expect(mac.sleeper.calls == 1)
        #expect(mac.answers.count == 1)
    }

    @Test func sleepBringsALaterEndCloser() {
        let mac = TestMac(.on(3600))
        #expect(mac.run(.sleep).answer?.code == .done)
        #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(120))
        #expect(mac.memory.movedEnd == MovedEnd(end: Fixture.now.addingTimeInterval(120),
                                                        before: Fixture.now.addingTimeInterval(3600)))
    }

    /// Repeating the command must not push the end away.
    @Test func sleepNeverMovesTheEndLater() {
        let mac = TestMac()
        _ = mac.run(.sleep)
        mac.wait(30)
        let (answer, client) = mac.run(.sleep)
        #expect(answer == TerminalAnswer("Stay Awake already ends at 15:10. This Mac then goes to sleep.", .done))
        #expect(client.limits.isEmpty)
        #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(120))
        // And `cancel` still knows the end from before the first one.
        #expect(mac.run(.cancel).answer?.code == .done)
        #expect(mac.engine.state.deadline == nil)
    }

    @Test func sleepWithStayAwakeOffChangesNothing() {
        let mac = TestMac(.off)
        mac.lid(closed: false, causesSleep: false)
        let (answer, client) = mac.run(.sleep)
        #expect(answer == TerminalAnswer("Nothing changed. Stay Awake is off. Your Mac sleeps when you close the lid. "
                                         + "Battery 82%. The lid is open.", .nothingToDo))
        #expect(client.limits.isEmpty)
        #expect(mac.flag.writes.isEmpty)
    }

    @Test func sleepSaysWhenAnotherAppKeepsTheMacAwake() {
        let mac = TestMac(.off)
        mac.flag.value = true
        mac.wait(30)
        let answer = mac.run(.sleep).answer
        #expect(answer?.text.hasPrefix("Nothing changed. Another app turned off sleep. "
                                       + "Your Mac stays awake with the lid closed.") == true)
        #expect(answer?.code == .nothingToDo)
    }

    @Test func sleepSaysWhatHappensWithTheLidOpen() {
        let mac = TestMac()
        mac.lid(closed: false, causesSleep: true)
        #expect(mac.run(.sleep).answer?.text == "Stay Awake ends at 15:10, in 2 minutes. The lid is open, so this Mac "
                + "then sleeps when you close the lid, or once it is idle, unless an external display, an app or a "
                + "setting prevents that.")
        mac.wait(120)
        #expect(mac.sleeper.calls == 0)
    }

    @Test func sleepSaysWhatHappensWithAnExternalDisplay() {
        let mac = TestMac()
        mac.lid(closed: true, causesSleep: false)
        #expect(mac.run(.sleep).answer?.text == "Stay Awake ends at 15:10, in 2 minutes. An external display or another "
                + "app keeps this Mac awake with the lid closed, so it then sleeps only once it is idle, unless an app or "
                + "a setting prevents that.")
        #expect(mac.run(.status).answer?.text.hasSuffix(" The lid is closed.") == true)
        mac.wait(120)
        #expect(mac.sleeper.calls == 0)
        // Now the menu's “sleeps when you close the lid” alone would mislead.
        #expect(mac.run(.status).answer?.text.hasSuffix(" The lid is closed, but an external display or another app "
                                                        + "keeps this Mac awake.") == true)
    }

    /// The mode ends (here from the menu) while the command is on its way: it must not come back on.
    @Test func sleepNeverTurnsStayAwakeOn() {
        let mac = TestMac()
        let (answer, client) = mac.run(.sleep) { client in client.before = { _ = mac.engine.setNormal() } }
        #expect(answer?.text.hasPrefix("Nothing changed. Stay Awake is off.") == true)
        #expect(answer?.code == .nothingToDo)
        #expect(client.limits.count == 1)
        #expect(mac.flag.writes == [true, false])
        #expect(mac.memory.movedEnd == nil)
    }

    @Test func sleepTriesAgainAfterAChangeAtTheSameMoment() {
        let mac = TestMac()
        let (answer, client) = mac.run(.sleep) { client in
            client.before = {
                client.before = nil
                mac.turnOn(3600)
            }
        }
        #expect(answer?.code == .done)
        #expect(client.limits == [120, 120])
        #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(120))
        #expect(mac.memory.movedEnd?.before == Fixture.now.addingTimeInterval(3600))
    }

    @Test func sleepGivesUpAfterTheSecondChange() {
        let mac = TestMac()
        let (answer, client) = mac.run(.sleep) { client in client.before = { mac.turnOn(3600) } }
        #expect(answer == TerminalAnswer("The status changed at the same moment. Try again.", .tryAgain))
        #expect(client.limits.count == 2)
        #expect(mac.memory.movedEnd == nil)
    }

    // MARK: sleep with a time (it is 15:08)

    @Test func sleepAtATimeEndsStayAwakeThen() {
        let mac = TestMac()
        let (answer, client) = mac.run(.sleep, at: "23:30")
        #expect(answer == TerminalAnswer("Stay Awake ends at 23:30, in 8 hours, 22 minutes. If the lid is still closed, "
                                         + "this Mac then goes to sleep.", .done))
        #expect(client.limits == [30_120])
        #expect(mac.engine.state.deadline == Fixture.date(14, 23, 30))
        mac.wait(30_119)
        #expect(mac.engine.state.mode == .noSleep)
        mac.wait(1)
        #expect(mac.engine.state.mode == .normal)
        #expect(mac.sleeper.calls == 1)
    }

    /// Text such as "7:00" is on a 24-hour clock also where the answer is not.
    @Test func aTimeThatHasPassedMeansTomorrow() {
        let mac = TestMac()
        #expect(mac.run(.sleep, at: "7:00").answer?.text
            .hasPrefix("Stay Awake ends at 07:00 tomorrow, in 15 hours, 52 minutes. ") == true)
        #expect(mac.engine.state.deadline == Fixture.date(15, 7, 0))
        #expect(TestMac().run(.sleep, at: "15:07", locale: "en_US").answer?.text
            .hasPrefix("Stay Awake ends at 3:07 PM tomorrow, in 23 hours, 59 minutes. ") == true)
    }

    /// Never sooner than in two minutes: the answer has to reach a phone first. The minute that is running is not
    /// tomorrow's.
    @Test(arguments: [("15:08", 120), ("15:09", 120), ("15:10", 120), ("15:11", 140), ("15:07", 86_300)])
    func aTimeThatIsAlmostHere(_ time: String, _ limit: TimeInterval) {
        let mac = TestMac()
        mac.time.advance(40)
        let (answer, client) = mac.run(.sleep, at: time)
        #expect(client.limits == [limit])
        #expect(answer?.code == .done)
        if limit == 120 {
            #expect(answer?.text == "Stay Awake ends at 15:10, in 2 minutes. This Mac then goes to sleep.")
        }
    }

    /// The end is at 15:10, and it is 15:09:10.
    @Test(arguments: [("15:11", 190), ("15:10", 120), ("15:09", 120), (nil, 120)])
    func aTimeThatIsAlmostHereMovesOnlyASoonerEnd(_ time: String?, _ end: TimeInterval) {
        let mac = TestMac(.on(120))
        mac.time.advance(70)
        #expect(mac.run(.sleep, at: time).answer?.code == .done)
        #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(end))
    }

    @Test func aTimeReplacesASoonerEndAndALaterOne() {
        for limit: TimeInterval in [3600, 60_000] {
            let mac = TestMac(.on(limit))
            #expect(mac.run(.sleep, at: "20:00").answer?.code == .done)
            #expect(mac.engine.state.deadline == Fixture.date(14, 20, 0))
        }
        // Also the two minutes of a `sleep` before it.
        let mac = TestMac()
        _ = mac.run(.sleep)
        _ = mac.run(.sleep, at: "20:00")
        #expect(mac.engine.state.deadline == Fixture.date(14, 20, 0))
    }

    /// The helper counts from the moment it gets the limit, so its end is a little after the full minute.
    @Test func theSameTimeAgainChangesNothing() {
        let mac = TestMac()
        _ = mac.run(.sleep, at: "20:00") { client in client.before = { mac.time.advance(0.02) } }
        #expect(mac.engine.state.deadline?.timeIntervalSince(Fixture.date(14, 20, 0)) ?? 0 > 0)
        mac.wait(600)
        let (answer, client) = mac.run(.sleep, at: "20:00")
        #expect(answer == TerminalAnswer("Stay Awake already ends at 20:00. If the lid is still closed, this Mac then goes "
                                         + "to sleep.", .done))
        #expect(client.limits.isEmpty)
        // Nor does it push the end away in the last two minutes.
        mac.wait(16_860)
        #expect(mac.run(.sleep, at: "20:00").answer?.text
                == "Stay Awake already ends at 20:00. This Mac then goes to sleep.")
        #expect(mac.run(.cancel).answer?.code == .done)
        #expect(mac.engine.state.deadline == nil)
    }

    /// One “no” takes back all of them: the Mac must not go to sleep at a time the user gave up earlier.
    @Test func cancelGoesBackToBeforeTheFirstSleep() {
        for limit: TimeInterval? in [nil, 3600] {
            let mac = TestMac(.on(limit))
            _ = mac.run(.sleep, at: "23:30")
            _ = mac.run(.sleep, at: "22:00")
            _ = mac.run(.sleep)
            #expect(mac.run(.cancel).answer?.code == .done)
            #expect(mac.engine.state.deadline == limit.map { Fixture.now.addingTimeInterval($0) })
        }
        // But not past an end the user has set in the menu since, even at the same time as `sleep`: the two are
        // milliseconds apart.
        for limit in [7200, 30_120.002] {
            let mac = TestMac()
            _ = mac.run(.sleep, at: "23:30")
            mac.turnOn(limit)
            _ = mac.run(.sleep)
            _ = mac.run(.cancel)
            #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(limit))
        }
    }

    /// The end that `sleep` moved later stays, whether the one from before is still to come or has passed: after a “no”
    /// the Mac must not go to sleep sooner.
    @Test(arguments: [60, 7200])
    func cancelNeverBringsTheEndCloser(_ seconds: TimeInterval) {
        let mac = TestMac(.on(3600))
        _ = mac.run(.sleep, at: "20:00")
        mac.wait(seconds)
        let (answer, client) = mac.run(.cancel)
        #expect(answer?.text.hasPrefix("Nothing changed: the time limit from before, 16:08, is no later. To stay awake "
                                       + "longer, give “Doppio sleep” a later time. Stay Awake is on until 20:00.") == true)
        #expect(answer?.code == .nothingToDo)
        #expect(client.limits.isEmpty)
        #expect(mac.run(.sleep, at: "23:30").answer?.code == .done)
        #expect(mac.engine.state.deadline == Fixture.date(14, 23, 30))
    }

    /// Until then the lid can still open or close.
    @Test func aLaterEndSaysWhatTheLidDecides() {
        let mac = TestMac()
        mac.lid(closed: false, causesSleep: true)
        #expect(mac.run(.sleep, at: "16:00").answer?.text == "Stay Awake ends at 16:00, in 52 minutes. The lid is open "
                + "now. If it is closed by then, this Mac goes to sleep; if not, it sleeps when you close the lid, or once "
                + "it is idle, unless an external display, an app or a setting prevents that.")
        mac.lid(closed: true, causesSleep: false)
        #expect(mac.run(.sleep, at: "17:00").answer?.text == "Stay Awake ends at 17:00, in 1 hour, 52 minutes. An "
                + "external display or another app keeps this Mac awake with the lid closed. If that is still so then, it "
                + "sleeps only once it is idle, unless an app or a setting prevents that.")
    }

    /// The menu warns by the same estimate. On the phone nobody sees the menu.
    @Test func aLaterEndSaysThatTheBatteryEndsStayAwakeSooner() {
        let mac = TestMac()
        mac.power.current.timeToEmptyMinutes = 300
        mac.wait(0)
        let battery = "The battery will probably end Stay Awake sooner, around 18:50, unless you connect power."
        for start in ["Stay Awake ends at 23:30, in 8 hours, 22 minutes.", "Stay Awake already ends at 23:30."] {
            #expect(mac.run(.sleep, at: "23:30").answer?.text
                    == "\(start) If the lid is still closed, this Mac then goes to sleep. \(battery)")
        }
        // Not when it lasts about as long, nor for the two minutes.
        #expect(mac.run(.sleep, at: "18:55").answer?.text.hasSuffix("this Mac then goes to sleep.") == true)
        #expect(mac.run(.sleep).answer?.text.hasSuffix("This Mac then goes to sleep.") == true)
    }

    /// The estimate is rounded down to five minutes, here to the day before. It is neither past nor “tomorrow”.
    @Test func aBatteryThatIsAlmostEmptyJustAfterMidnight() {
        let mac = TestMac()
        mac.power.current.batteryPercent = 21
        mac.power.current.timeToEmptyMinutes = 31
        mac.wait(32_040)
        let answer = mac.run(.sleep, at: "7:00").answer
        #expect(answer?.text.hasSuffix(" sooner, around 00:02, unless you connect power.") == true)
    }

    @Test func aTimeDoesNotTurnStayAwakeOn() {
        let mac = TestMac(.off)
        let (answer, client) = mac.run(.sleep, at: "23:30")
        #expect(answer?.text.hasPrefix("Nothing changed. Stay Awake is off.") == true)
        #expect(answer?.code == .nothingToDo)
        #expect(client.limits.isEmpty && mac.flag.writes.isEmpty)
    }

    /// Poland, 28 March 2027: after 01:59 comes 03:00. On 31 October 02:30 comes twice.
    @Test func aTimeOnTheDaysTheClocksChange() throws {
        let calendar = Fixture.calendar("pl_PL")
        func date(_ month: Int, _ day: Int, _ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour)))
        }
        let halfPastTwo = ClockTime(hour: 2, minute: 30)
        let spring = try date(3, 27, 23), autumn = try date(10, 30, 23)
        #expect(halfPastTwo.next(after: spring, calendar: calendar) == (try date(3, 28, 3)))
        #expect(halfPastTwo.next(after: autumn, calendar: calendar).timeIntervalSince(autumn) == 3.5 * 3600)
        let seven = ClockTime(hour: 7, minute: 0)
        #expect(seven.next(after: spring, calendar: calendar).timeIntervalSince(spring) == 7 * 3600)
        #expect(seven.next(after: autumn, calendar: calendar).timeIntervalSince(autumn) == 9 * 3600)
    }

    // MARK: cancel

    @Test func cancelRemovesTheEndAgain() {
        let mac = TestMac()
        _ = mac.run(.sleep)
        mac.wait(100)
        #expect(mac.run(.cancel).answer == TerminalAnswer("Canceled. Stay Awake is on, no time limit.", .done))
        mac.wait(3600)
        #expect(mac.engine.state.mode == .noSleep)
        #expect(mac.sleeper.calls == 0)
        // Once is enough. The answer must not suggest a time now: there is no end.
        let again = mac.run(.cancel).answer
        #expect(again?.text.hasPrefix("Nothing to cancel. Stay Awake is on, no time limit.") == true)
        #expect(again?.code == .nothingToDo)
    }

    @Test func cancelRestoresTheLimitFromBefore() {
        let mac = TestMac(.on(3600))
        _ = mac.run(.sleep)
        mac.wait(60)
        #expect(mac.run(.cancel).answer == TerminalAnswer("Canceled. Stay Awake is on until 16:08.", .done))
        #expect(mac.engine.state.deadline == Fixture.now.addingTimeInterval(3600))
    }

    /// Only `sleep` can be taken back. An end set in the menu is the owner's.
    @Test func cancelLeavesAnEndFromTheMenu() {
        let mac = TestMac(.on(110))
        #expect(mac.run(.sleep).answer?.text.hasPrefix("Stay Awake already ends at 15:09.") == true)
        let (answer, client) = mac.run(.cancel)
        #expect(answer?.text.hasPrefix("Nothing to cancel: there is no record that “Doppio sleep” set this end. To "
                                       + "stay awake longer, give “Doppio sleep” a later time. Stay Awake is on until "
                                       + "15:09.") == true)
        #expect(answer?.code == .nothingToDo)
        #expect(client.limits.isEmpty)

        // Also one that is close to the end `sleep` set.
        let changed = TestMac()
        _ = changed.run(.sleep)
        changed.turnOn(125)
        #expect(changed.run(.cancel).answer?.code == .nothingToDo)
        #expect(changed.engine.state.deadline == Fixture.now.addingTimeInterval(125))
    }

    @Test func cancelNeverTurnsStayAwakeOn() {
        let mac = TestMac()
        _ = mac.run(.sleep)
        mac.wait(120)
        let (late, client) = mac.run(.cancel)
        #expect(late?.text.hasPrefix("Nothing to cancel. Stay Awake is off.") == true)
        #expect(late?.code == .nothingToDo)
        #expect(client.limits.isEmpty)

        // The end comes while the command is on its way.
        let racing = TestMac()
        _ = racing.run(.sleep)
        racing.time.advance(119)
        let answer = racing.run(.cancel) { client in client.before = { racing.wait(1) } }.answer
        #expect(answer?.code == .nothingToDo)
        #expect(racing.engine.state.mode == .normal)
        #expect(racing.flag.writes == [true, false])
    }

    @Test func cancelLeavesALimitThatIsAboutToEnd() {
        let mac = TestMac(.on(130))
        _ = mac.run(.sleep)
        mac.wait(90)
        let (answer, client) = mac.run(.cancel)
        #expect(answer?.text.hasPrefix("Nothing changed: the time limit from before, 15:10, is no later. To stay awake "
                                       + "longer, give “Doppio sleep” a later time. Stay Awake is on until 15:10.") == true)
        #expect(answer?.code == .nothingToDo)
        #expect(client.limits.isEmpty)
    }

    /// `cancel` is another process than `sleep`, so the change has to reach the file, here one in the temporary folder.
    /// macOS (cfprefsd) may write it a few milliseconds later.
    @Test func theEndIsKeptInTheSettings() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "doppio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appending(path: "settings").path
        func inTheFile() -> MovedEnd? {
            MovedEnd(NSDictionary(contentsOfFile: "\(app).plist")?["movedEnd"] as? [String: Any])
        }
        #expect(SettingsMemory(app: app).movedEnd == nil)
        // With the fraction of a second: `cancel` goes by the exact end.
        let end = Fixture.date(14, 15, 10).addingTimeInterval(0.002_137)
        for change in [MovedEnd(end: end, before: end.addingTimeInterval(3600)), MovedEnd(end: end, before: nil)] {
            SettingsMemory(app: app).movedEnd = change
            #expect(SettingsMemory(app: app).movedEnd == change)
            let latest = Date().addingTimeInterval(5)
            while inTheFile() != change, Date() < latest { try await Task.sleep(for: .milliseconds(5)) }
            #expect(inTheFile() == change)
        }
        #expect(MovedEnd([:]) == nil)
    }

    // MARK: status

    @Test func statusSaysWhatTheMenuSays() {
        let (answer, client) = TestMac(.on(3600)).run(.status)
        #expect(answer == TerminalAnswer("Stay Awake is on until 16:08. 1 hour remaining. Your Mac stays awake with the "
                                         + "lid closed. Battery 82%. Stay Awake ends below 20%. The lid is closed.", .done))
        #expect(client.limits.isEmpty)
        #expect(TestMac(.off).run(.status).answer?.code == .done)
    }

    @Test func timesFollowTheClockOfTheRegion() {
        #expect(TestMac().run(.sleep, locale: "en_US").answer?.text.hasPrefix("Stay Awake ends at 3:10 PM, in") == true)
        #expect(TestMac().run(.sleep, locale: "pl_PL").answer?.text.hasPrefix("Stay Awake ends at 15:10, in") == true)
        // The words, the day's name too, stay English.
        #expect(TestMac(.on(200_000)).run(.status, locale: "pl_PL").answer?.text
            .hasPrefix("Stay Awake is on until Wednesday, December 16 at 22:41.") == true)
    }

    // MARK: The helper

    @Test func aHelperThatCannotBeReached() {
        let expected: [(LinkProblem, String, TerminalAnswer.Code)] = [
            (.notRunning, "Doppio helper isn’t running, or a sandbox keeps this command away from it.", .noHelper),
            (.notResponding, "Doppio helper isn’t responding.", .noHelper),
            (.otherVersion, "Doppio helper version doesn’t match. Reinstall Doppio.", .otherVersion),
            (.unreadable, "Unreadable response from the helper. Reinstall Doppio.", .otherVersion),
        ]
        for command in TerminalCommand.allCases {
            for (problem, text, code) in expected {
                let mac = TestMac()
                let (answer, client) = mac.run(command) { $0.link = .unavailable(problem) }
                #expect(answer == TerminalAnswer(text, code))
                #expect(client.limits.isEmpty)
                #expect(mac.answers.count == 1)
            }
        }
    }

    /// The helper may still carry the change out, so the answer does not say that nothing changed. A link lost
    /// meanwhile adds nothing.
    @Test func noAnswerToAChange() {
        let mac = TestMac()
        let (none, client) = mac.run(.sleep) { $0.silent = true }
        #expect(none == nil)
        client.onLink?(.unavailable(.notRunning))
        #expect(mac.answers.isEmpty)
        mac.time.advance(10)
        #expect(mac.answers == [TerminalAnswer("Doppio helper isn’t responding. The change may still go through: check "
                                               + "with “Doppio status”.", .tryAgain)])
        #expect(mac.memory.movedEnd == nil)
    }
}

/// The program's own way to the helper: XPC and JSON, over an anonymous listener (no launchd, no root, the flag in
/// memory).
@Suite struct TerminalCommandXPCTests {
    @Test func sleepReachesTheHelperAndLeavesTheModeOn() async throws {
        let flag = MemoryFlag()
        let engine = HelperEngine(flag: flag, power: FixedPower(), sleeper: RecordingSleeper(), store: MemoryStore(),
                                  bootSessionUUID: "b")
        engine.pause = { _ in }
        let queue = DispatchQueue(label: "test.terminal.engine")
        let server = HelperXPCServer(engine: engine, queue: queue) { _ in true }
        queue.sync {
            server.start()
            _ = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: nil)
        }
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        defer { listener.invalidate() }

        let memory = Memory()
        func answer(to command: TerminalCommand) async -> TerminalAnswer {
            let callbacks = DispatchQueue(label: "test.terminal.\(command)")
            let client = XPCHelperClient(callbackQueue: callbacks) { NSXPCConnection(listenerEndpoint: listener.endpoint) }
            return await withCheckedContinuation { continuation in
                TerminalRun(command, at: nil, client: client, memory: memory, lid: { (true, true) },
                            delay: { callbacks.asyncAfter(deadline: .now() + $0, execute: DispatchWorkItem(block: $1)) },
                            finish: { continuation.resume(returning: $0) }).start()
            }
        }

        let sleep = await answer(to: .sleep)
        #expect(sleep.code == .done && sleep.text.contains(", in 2 minutes. This Mac then goes to sleep."), "\(sleep.text)")
        let end = try #require(queue.sync { engine.state.deadline })
        #expect(abs(end.timeIntervalSinceNow - TerminalRun.leadTime) < 5)
        #expect(queue.sync { engine.state.mode } == .noSleep)
        #expect(queue.sync { flag.value })

        let status = await answer(to: .status)
        #expect(status.code == .done)
        #expect(status.text.hasPrefix("Stay Awake is on until "), "\(status.text)")

        // The end came back through JSON, and `cancel` still recognizes it.
        let cancel = await answer(to: .cancel)
        #expect(cancel == TerminalAnswer("Canceled. Stay Awake is on, no time limit.", .done))
        #expect(queue.sync { engine.state.deadline } == nil)
    }
}
