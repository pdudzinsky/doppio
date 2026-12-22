import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

// The daemon says why with codes; the menu words them: a notice's reason and kind of row, what blocks turning
// the mode on, and why a command was refused. These tests run the real HelperEngine on the in-memory fakes and
// check the code it sends together with the Polish the menu shows for it, so a change on either side fails here
// instead of quietly turning a warning into an info row or losing the "!" and the guide button.

/// HelperEngine on MemoryFlag, FixedPower and MemoryStore, with a clock driven by hand; started on creation.
final class EngineRig {
    final class Clock { var now = Fixture.now }

    static let healthy = PowerSnapshot(onBattery: true, batteryPercent: 80, timeToEmptyMinutes: 300,
                                       batteryTemperatureC: 30)

    let clock: Clock
    let flag: MemoryFlag
    let power: FixedPower
    let store: MemoryStore
    let engine: HelperEngine

    init(_ snapshot: PowerSnapshot = EngineRig.healthy, flag value: Bool = false, store initial: StoreLoad = .missing,
         boot: String = "boot-1") {
        let clock = Clock()
        self.clock = clock
        flag = MemoryFlag(value)
        power = FixedPower(snapshot)
        store = MemoryStore(initial)
        engine = HelperEngine(flag: flag, power: power, sleeper: RecordingSleeper(), store: store,
                              bootSessionUUID: boot, now: { clock.now })
        engine.pause = { _ in }
        engine.start()
    }

    var state: HelperState { engine.state }

    /// setNoSleep the way the app sends it.
    @discardableResult
    func turnOn(for duration: TimeInterval? = nil) -> HelperReply {
        engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: duration)
    }

    /// Time passes (and the power changes), then the daemon's regular tick.
    func later(_ seconds: TimeInterval, power snapshot: PowerSnapshot? = nil) {
        clock.now = clock.now.addingTimeInterval(seconds)
        if let snapshot { power.current = snapshot }
        engine.tick()
    }

    /// "Bez uśpienia" on, then the power changes and the daemon ticks.
    static func tripped(by snapshot: PowerSnapshot) -> EngineRig {
        let rig = EngineRig()
        rig.turnOn()
        rig.later(30, power: snapshot)
        return rig
    }
}

@Suite struct DaemonNoticeTests {
    typealias F = Fixture

    /// The daemon's notice, and how the menu shows it: the reason and the kind of row.
    func expectNotice(_ rig: EngineRig, _ code: HelperState.Notice, _ reason: String, _ cause: MenuText.Cause,
                      sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(rig.state.mode == .normal, sourceLocation: sourceLocation)
        let notice = try #require(rig.state.notice, sourceLocation: sourceLocation)
        #expect(notice == code, sourceLocation: sourceLocation)
        #expect(Fixture.pl.noticeReason(notice).shown == reason, sourceLocation: sourceLocation)
        #expect(notice.cause == cause, sourceLocation: sourceLocation)
    }

    @Test func batteryLevel() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: true, batteryPercent: 19, timeToEmptyMinutes: 200))
        try expectNotice(rig, .guardTrip(.batteryLow(percent: 19, limitPercent: 20)), "bateria 19\u{00A0}%", .battery)
    }

    @Test func batteryTimeLeft() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: true, batteryPercent: 50, timeToEmptyMinutes: 20))
        try expectNotice(rig, .guardTrip(.batteryTimeLow(limitMinutes: 30)), "zostało mniej niż 30\u{00A0}min baterii", .battery)
    }

    @Test func criticalBattery() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: true, batteryPercent: 60, timeToEmptyMinutes: 200,
                                                      batteryWarning: true))
        try expectNotice(rig, .guardTrip(.batteryCritical), "krytyczny poziom baterii", .battery)
    }

    @Test func batteryTemperature() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: true, batteryPercent: 80, timeToEmptyMinutes: 300,
                                                      batteryTemperatureC: 46))
        try expectNotice(rig, .guardTrip(.batteryHot(limitCelsius: 45)), "bateria za gorąca", .batteryHeat)
    }

    @Test func thermalPressure() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: false, batteryPercent: 100, thermalLevel: 3))
        try expectNotice(rig, .guardTrip(.overheated), "Mac za gorący", .heat)
    }

    @Test func heavyPressureWithTheLidClosedForAMinute() throws {
        let heavy = PowerSnapshot(onBattery: false, batteryPercent: 100, thermalLevel: 2, lidClosed: true)
        let rig = EngineRig.tripped(by: heavy)
        #expect(rig.state.mode == .noSleep)
        rig.later(60)
        try expectNotice(rig, .guardTrip(.overheated), "Mac za gorący", .heat)
    }

    @Test func anotherProgramRestoredSleep() throws {
        let rig = EngineRig()
        rig.turnOn()
        rig.flag.value = false
        rig.later(30)
        try expectNotice(rig, .restoredByAnotherProgram, "uśpienie przywrócił inny program", .info)
    }

    @Test func restartOfTheMac() throws {
        let saved = PersistedState(mode: .noSleep, owned: true, baseVersion: 7, bootSessionUUID: "old", cleanExit: true)
        let rig = EngineRig(flag: true, store: .loaded(saved), boot: "new")
        try expectNotice(rig, .systemRestarted, "restart systemu", .info)
    }

    @Test func helperCrash() throws {
        let saved = PersistedState(mode: .noSleep, owned: true, baseVersion: 7, bootSessionUUID: "boot-1", cleanExit: false)
        let rig = EngineRig(flag: true, store: .loaded(saved))
        try expectNotice(rig, .helperCrashed, "awaria pomocnika", .crash)
    }

    @Test func unreadableStateWithTheFlagSet() throws {
        let rig = EngineRig(flag: true, store: .unreadable)
        try expectNotice(rig, .helperCrashed, "awaria pomocnika", .crash)
    }

    @Test func appGoneForTheLease() throws {
        let rig = EngineRig()
        rig.turnOn()
        rig.engine.leaseExpired()
        try expectNotice(rig, .appGone, "Doppio nie działało", .info)
    }

    @Test func helperStopped() throws {
        let rig = EngineRig()
        rig.turnOn()
        rig.engine.terminate()
        try expectNotice(rig, .helperStopped, "pomocnik zatrzymany", .info)
    }

    /// The menu shows a guard's notice as a warning with its time, and the dot until the menu opens; VoiceOver
    /// says it when it arrives.
    @Test func theHeaderRowOfAGuardNotice() throws {
        let rig = EngineRig.tripped(by: PowerSnapshot(onBattery: true, batteryPercent: 19, timeToEmptyMinutes: 200))
        let c = F.pl.content(rig.state, unread: true, noticeAt: F.date(14, 14, 31))
        #expect(c.icon.badge == .notice)
        #expect(c.header.rows.first?.summary == "exclamationmark.triangle.fill | Zakończono o 14:31: bateria 19 % | "
            + "Podłącz zasilacz, aby włączyć ponownie.")
        #expect(plain(c.statusDescription) == "Doppio – tryb bez uśpienia zakończony o 14:31 (bateria 19 %)")
        let notice = try #require(rig.state.notice)
        #expect(Fixture.pl.noticeAnnouncement(notice) == "Tryb bez uśpienia zakończony: bateria 19 procent.")
    }

    /// After a restart the notice is in the first state: no time, an info row.
    @Test func theHeaderRowOfARestart() {
        let saved = PersistedState(mode: .noSleep, owned: true, baseVersion: 7, bootSessionUUID: "old", cleanExit: true)
        let rig = EngineRig(flag: true, store: .loaded(saved), boot: "new")
        let c = F.pl.content(rig.state)
        #expect(c.header.rows.map(\.summary) == ["info.circle | Zakończono: restart systemu", "battery.75percent | Bateria 80 %"])
        #expect(c.statusDescription == "Doppio – tryb bez uśpienia zakończony (restart systemu)")
    }

    /// An expired limit ends without a notice: the menu shows the quiet row and no dot.
    @Test func anExpiredLimitLeavesNoNotice() {
        let rig = EngineRig()
        rig.turnOn(for: 3600)
        var facts = LocalFacts(startedAt: rig.clock.now)
        _ = facts.received(rig.state, now: rig.clock.now)
        rig.later(3600)
        #expect(rig.state.mode == .normal)
        #expect(rig.state.notice == nil)
        _ = facts.received(rig.state, now: rig.clock.now)
        #expect(facts.limitEndedAt == F.date(14, 16, 8))
        #expect(!facts.noticeUnread)
        let c = F.pl.content(rig.state, unread: facts.noticeUnread, limitEndedAt: facts.limitEndedAt, now: rig.clock.now)
        #expect(c.header.rows.first?.title == "Limit minął o 16:08")
        #expect(c.icon.badge == .none)
    }
}

@Suite struct DaemonBlockerTests {
    typealias F = Fixture

    /// The power, the daemon's blocker, the header row the menu shows for it, and the alert after a refusal.
    @Test(arguments: [
        (PowerSnapshot(onBattery: true, batteryPercent: 22, timeToEmptyMinutes: 200),
         HelperState.EnableBlocker.batteryBelowEnable(percent: 22, requiredPercent: 25),
         "Bateria 22 %: włączenie wymaga 25 % | Podłącz zasilacz albo naładuj baterię.",
         "Bateria 22 %: włączenie wymaga 25 %. Podłącz zasilacz albo naładuj baterię."),
        (PowerSnapshot(onBattery: false, batteryPercent: 100, thermalLevel: 3), .guardTrip(.overheated),
         "Mac jest za gorący | Poczekaj, aż ostygnie.",
         "Tryb bez uśpienia jest niedostępny: Mac za gorący. Poczekaj, aż Mac ostygnie."),
        (PowerSnapshot(onBattery: true, batteryPercent: 80, timeToEmptyMinutes: 300, batteryTemperatureC: 46),
         .guardTrip(.batteryHot(limitCelsius: 45)), "Bateria jest za gorąca | Poczekaj, aż ostygnie.",
         "Tryb bez uśpienia jest niedostępny: bateria za gorąca. Poczekaj, aż bateria ostygnie."),
        (PowerSnapshot(onBattery: false, batteryPercent: 100, batteryWarning: true), .guardTrip(.batteryCritical),
         "Poziom baterii jest krytyczny | Podłącz zasilacz.",
         "Tryb bez uśpienia jest niedostępny: krytyczny poziom baterii. Podłącz zasilacz."),
        (PowerSnapshot(onBattery: true, batteryPercent: 50, timeToEmptyMinutes: 20), .guardTrip(.batteryTimeLow(limitMinutes: 30)),
         "Zostało mniej niż 30 min baterii | Podłącz zasilacz.",
         "Tryb bez uśpienia jest niedostępny: zostało mniej niż 30 min baterii. Podłącz zasilacz."),
    ])
    func guardBlockers(_ example: (PowerSnapshot, HelperState.EnableBlocker, String, String)) throws {
        let rig = EngineRig(example.0)
        #expect(rig.state.enableBlocker == example.1)
        let c = F.pl.content(rig.state)
        #expect(c.icon.badge == .none)
        #expect(c.header.rows.map(\.summary) == ["exclamationmark.triangle.fill | \(example.2)"])
        #expect(!c.mode.enabled)
        let reply = rig.turnOn()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .blocked(example.1))
        let alert = try #require(Fixture.pl.alert(.enable, .reply(reply)))
        #expect(plain(alert.text) == example.3)
        #expect(!alert.offersGuide)
    }

    @Test func foreignFlag() throws {
        let rig = EngineRig(flag: true)
        #expect(rig.state.enableBlocker == .foreignFlag)
        let c = F.pl.content(rig.state)
        #expect(c.icon.badge == .alert)
        #expect(c.header.title == "Uśpienie wyłączył inny program")
        #expect(!c.restoreSleep.hidden)
        let reply = rig.turnOn()
        #expect(reply.refusal == .blocked(.foreignFlag))
        let alert = try #require(Fixture.pl.alert(.enable, .reply(reply)))
        #expect(alert.text == "Uśpienie wyłączył inny program. Wybierz „Przywróć uśpienie”.")
        #expect(!alert.offersGuide)
    }

    @Test func failedSave() throws {
        let rig = EngineRig()
        rig.store.failSaves = true
        let reply = rig.turnOn()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .blocked(.cannotSaveState))
        #expect(reply.state.enableBlocker == .cannotSaveState)
        let c = F.pl.content(reply.state)
        #expect(c.icon.badge == .alert)
        #expect(c.statusDescription == "Doppio – pomocnik nie może zapisać stanu")
        #expect(c.header.rows.first?.summary == "exclamationmark.triangle.fill | Pomocnik Doppio nie może zapisać stanu | "
            + "Wybierz „Instrukcja awaryjna”.")
        let alert = try #require(Fixture.pl.alert(.enable, .reply(reply)))
        #expect(alert.text == "Pomocnik Doppio nie może zapisać stanu. Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
    }

    @Test func untrustedStateDirectory() {
        let rig = EngineRig()
        rig.engine.failClosed("test")
        #expect(rig.state.enableBlocker == .cannotSaveState)
        let c = F.pl.content(rig.state)
        #expect(c.icon.badge == .alert)
        #expect(c.statusDescription == "Doppio – pomocnik nie może zapisać stanu")
    }
}

@Suite struct DaemonRefusalTests {
    typealias F = Fixture

    @Test func flagThatCannotBeWritten() throws {
        let rig = EngineRig()
        rig.flag.writable = false
        let reply = rig.turnOn()
        #expect(reply.refusal == .blocked(.noFlagControl))
        let alert = try #require(Fixture.pl.alert(.enable, .reply(reply)))
        #expect(alert.text == "Doppio nie ma kontroli nad uśpieniem. Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
        // The state that comes with it: no control, "!", the recovery command.
        let c = F.pl.content(reply.state)
        #expect(c.icon.badge == .alert)
        #expect(!c.copyCommand.hidden)
    }

    @Test func flagThatCannotBeRead() throws {
        let rig = EngineRig()
        rig.flag.readable = false
        let reply = rig.turnOn()
        #expect(reply.refusal == .blocked(.noFlagControl))
        let alert = try #require(Fixture.pl.alert(.enable, .reply(reply)))
        #expect(alert.text == "Doppio nie ma kontroli nad uśpieniem. Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
    }

    @Test func foreignFlagThatCannotBeCleared() throws {
        let rig = EngineRig(flag: true)
        rig.flag.writable = false
        let reply = rig.engine.restoreForeignFlag()
        #expect(reply.refusal == .restoreFailed)
        let alert = try #require(Fixture.pl.alert(.restoreForeignFlag, .reply(reply)))
        #expect(alert.text == "Uśpienie może być nadal wyłączone. Wybierz „Instrukcja awaryjna”.")
        #expect(alert.offersGuide)
    }

    @Test func aLimitUnderAMinute() throws {
        let rig = EngineRig()
        let short = rig.turnOn(for: 30)
        #expect(short.refusal == .limitTooShort(minimumMinutes: 1))
        let alert = try #require(Fixture.pl.alert(.enable, .reply(short)))
        #expect(alert.text == "Ustaw co najmniej 1 minutę.")
        #expect(!alert.offersGuide)
    }

    @Test func restoringSleepOutsideNormalMode() throws {
        let rig = EngineRig()
        rig.turnOn()
        let notNormal = rig.engine.restoreForeignFlag()
        #expect(notNormal.refusal == .notInNormalMode)
        let alert = try #require(Fixture.pl.alert(.restoreForeignFlag, .reply(notNormal)))
        #expect(alert.text == "Najpierw wróć do trybu normalnego.")
        #expect(!alert.offersGuide)
    }

    @Test func staleBaseVersion() throws {
        let rig = EngineRig()
        let reply = rig.engine.setNoSleep(baseVersion: rig.state.baseVersion - 1, duration: nil)
        #expect(reply.outcome == .conflict)
        #expect(reply.refusal == nil)
        #expect(try #require(Fixture.pl.alert(.enable, .reply(reply))).text
                == "Stan zmienił się w tej samej chwili. Wybierz jeszcze raz.")
    }
}
