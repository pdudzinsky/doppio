import Foundation
import Testing
@testable import DoppioCore

final class TestClock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

/// The engine with everything it touches in memory: no pmset, no IOKit sleep, no files.
struct Rig {
    let flag: MemoryFlag
    let power: FixedPower
    let sleeper: RecordingSleeper
    let store: MemoryStore
    let clock: TestClock
    let engine: HelperEngine

    init(stored: StoreLoad = .missing, flag initial: Bool = false, boot: String = "boot-1") {
        let clock = TestClock()
        flag = MemoryFlag(initial)
        power = FixedPower()
        sleeper = RecordingSleeper()
        store = MemoryStore(stored)
        self.clock = clock
        engine = HelperEngine(flag: flag, power: power, sleeper: sleeper, store: store,
                              bootSessionUUID: boot, now: { clock.now })
        engine.pause = { _ in }
    }

    func started() -> Rig {
        engine.start()
        return self
    }

    @discardableResult
    func turnOn(for duration: TimeInterval? = nil) -> HelperReply {
        engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: duration)
    }

    var saved: PersistedState? {
        if case .loaded(let state) = store.stored { return state }
        return nil
    }
}

@Suite struct EngineTests {
    @Test func turningOnSavesTheIntentBeforePmsetRuns() {
        let rig = Rig().started()
        var savedAtWrite: PersistedState?
        rig.flag.onWrite = { _ in savedAtWrite = rig.saved }
        let reply = rig.turnOn()
        #expect(reply.outcome == .ok)
        #expect(reply.state.mode == .noSleep)
        #expect(reply.state.deadline == nil)
        #expect(rig.flag.value)
        #expect(savedAtWrite?.mode == .noSleep)
        #expect(savedAtWrite?.owned == true)
    }

    @Test func refusedBelow25PercentOnBattery() {
        let rig = Rig()
        rig.power.current.batteryPercent = 24
        rig.engine.start()
        let reply = rig.turnOn()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .blocked(.batteryBelowEnable(percent: 24, requiredPercent: 25)))
        #expect(rig.flag.writes.isEmpty)
    }

    @Test func staleBaseVersionIsAConflict() {
        let rig = Rig().started()
        let reply = rig.engine.setNoSleep(baseVersion: rig.engine.state.baseVersion + 5, duration: nil)
        #expect(reply.outcome == .conflict)
        #expect(!rig.flag.value)
    }

    @Test func limitUnderAMinuteIsRefused() {
        let rig = Rig().started()
        let reply = rig.turnOn(for: 30)
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .limitTooShort(minimumMinutes: 1))
        #expect(rig.flag.writes.isEmpty)
    }

    @Test func changingTheLimitDoesNotRunPmsetAgain() {
        let rig = Rig().started()
        rig.turnOn()
        let reply = rig.turnOn(for: 3600)
        #expect(reply.outcome == .ok)
        #expect(reply.state.deadline == rig.clock.now.addingTimeInterval(3600))
        #expect(rig.flag.writes == [true])
    }

    @Test func removingTheLimitKeepsTheMode() {
        let rig = Rig().started()
        rig.turnOn(for: 3600)
        let reply = rig.turnOn()
        #expect(reply.state.mode == .noSleep)
        #expect(reply.state.deadline == nil)
    }

    @Test func deadlineReturnsToNormal() {
        let rig = Rig().started()
        rig.turnOn(for: 600)
        rig.clock.now += 601
        rig.engine.tick()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == nil)
        #expect(!rig.flag.value)
    }

    @Test func guardEndsTheModeAndSaysWhy() {
        let rig = Rig().started()
        rig.turnOn()
        rig.power.current.batteryPercent = 19
        rig.engine.tick()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .guardTrip(.batteryLow(percent: 19, limitPercent: 20)))
        #expect(!rig.flag.value)
    }

    @Test func heavyThermalWithTheLidClosedTripsAfter60Seconds() {
        let rig = Rig().started()
        rig.turnOn()
        rig.power.current.thermalLevel = 2
        rig.power.current.lidClosed = true
        rig.engine.tick()
        #expect(rig.engine.state.mode == .noSleep)
        rig.clock.now += 61
        rig.engine.tick()
        #expect(rig.engine.state.notice == .guardTrip(.overheated))
        #expect(!rig.flag.value)
    }

    @Test func normalWithTheLidClosedSleepsExplicitly() {
        let rig = Rig().started()
        rig.turnOn()
        rig.power.current.lidClosed = true
        rig.power.current.clamshellCausesSleep = true
        _ = rig.engine.setNormal()
        #expect(!rig.flag.value)
        #expect(rig.sleeper.calls == 1)
    }

    @Test func normalWithTheLidOpenDoesNotSleep() {
        let rig = Rig().started()
        rig.turnOn()
        _ = rig.engine.setNormal()
        #expect(rig.sleeper.calls == 0)
    }

    @Test func cleanStopClearsTheFlagWithoutSleeping() {
        let rig = Rig().started()
        rig.turnOn()
        rig.power.current.lidClosed = true
        rig.power.current.clamshellCausesSleep = true
        rig.engine.terminate()
        #expect(!rig.flag.value)
        #expect(rig.sleeper.calls == 0)
        #expect(rig.saved?.cleanExit == true)
        #expect(rig.saved?.mode == .normal)
        #expect(rig.saved?.owned == false)
    }

    @Test func flagClearedFromOutsideIsReported() {
        let rig = Rig().started()
        rig.turnOn()
        rig.flag.value = false
        rig.engine.tick()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .restoredByAnotherProgram)
        #expect(rig.saved?.owned == false)
    }

    @Test func crashInNoSleepIsRecoveredAtStart() {
        let crashed = PersistedState(mode: .noSleep, owned: true, baseVersion: 4, bootSessionUUID: "boot-1", cleanExit: false)
        let rig = Rig(stored: .loaded(crashed), flag: true).started()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .helperCrashed)
        #expect(!rig.flag.value)
        #expect(rig.saved?.cleanExit == false)
    }

    @Test func newBootStartsInNormal() {
        let before = PersistedState(mode: .noSleep, owned: true, bootSessionUUID: "boot-0", cleanExit: true)
        let rig = Rig(stored: .loaded(before), flag: true, boot: "boot-1").started()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .systemRestarted)
        #expect(!rig.flag.value)
        #expect(rig.saved?.bootSessionUUID == "boot-1")
    }

    @Test func expiredLimitAtStartReturnsToNormal() {
        let before = PersistedState(mode: .noSleep, owned: true, deadline: Date(timeIntervalSince1970: 1_799_999_000),
                                    bootSessionUUID: "boot-1", cleanExit: true)
        let rig = Rig(stored: .loaded(before), flag: true).started()
        #expect(rig.engine.state.mode == .normal)
        #expect(!rig.flag.value)
    }

    @Test func unreadableStateClearsTheFlag() {
        let rig = Rig(stored: .unreadable, flag: true).started()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .helperCrashed)
        #expect(rig.engine.state.baseVersion == 2)
        #expect(!rig.flag.value)
        // Without the flag set there was nothing to end: no notice.
        #expect(Rig(stored: .unreadable).started().engine.state.notice == nil)
    }

    @Test func foreignFlagBlocksUntilRestored() {
        let rig = Rig(flag: true).started()
        #expect(rig.engine.state.foreignFlag)
        let refused = rig.turnOn()
        #expect(refused.outcome == .refused)
        #expect(refused.refusal == .blocked(.foreignFlag))
        #expect(refused.state.enableBlocker == .foreignFlag)
        let restored = rig.engine.restoreForeignFlag()
        #expect(restored.outcome == .ok)
        #expect(!restored.state.foreignFlag)
        #expect(!rig.flag.value)
        #expect(rig.turnOn().outcome == .ok)
    }

    @Test func foreignFlagGoneMeansNoBlock() {
        let rig = Rig(flag: true).started()
        rig.flag.value = false
        #expect(rig.turnOn().outcome == .ok)
    }

    @Test func pmsetFailureRollsBack() {
        let rig = Rig().started()
        rig.flag.writable = false
        let reply = rig.turnOn()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .blocked(.noFlagControl))
        #expect(reply.state.mode == .normal)
        #expect(!reply.state.flagControlOK)
        #expect(rig.saved?.owned == false)
    }

    @Test func unsavableStateNeverRunsPmset() {
        let rig = Rig().started()
        rig.store.failSaves = true
        let reply = rig.turnOn()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .blocked(.cannotSaveState))
        #expect(reply.state.enableBlocker == .cannotSaveState)
        #expect(rig.flag.writes.isEmpty)
    }

    @Test func untrustedDirectoryRefuses() {
        let rig = Rig()
        rig.engine.failClosed("test")
        rig.engine.start()
        #expect(rig.engine.state.enableBlocker == .cannotSaveState)
        #expect(rig.turnOn().refusal == .blocked(.cannotSaveState))
        #expect(rig.flag.writes.isEmpty)
    }

    @Test func appGoneForTheLeaseEndsTheMode() {
        let rig = Rig().started()
        rig.turnOn()
        rig.engine.leaseExpired()
        #expect(rig.engine.state.mode == .normal)
        #expect(rig.engine.state.notice == .appGone)
        #expect(!rig.flag.value)
    }

    @Test func dismissingTheNoticeClearsIt() {
        let rig = Rig().started()
        rig.turnOn()
        rig.engine.leaseExpired()
        #expect(rig.engine.setNormal().state.notice == nil)
        #expect(rig.saved?.notice == nil)
    }

    @Test func unreadableFlagKeepsOwnershipAndTheRetry() {
        let rig = Rig().started()
        rig.turnOn()
        rig.flag.writable = false
        _ = rig.engine.setNormal()
        #expect(rig.saved?.owned == true)
        rig.flag.readable = false
        rig.engine.tick()
        #expect(rig.saved?.owned == true)
        #expect(!rig.engine.state.foreignFlag)
        rig.flag.readable = true
        rig.flag.writable = true
        rig.engine.tick()
        #expect(!rig.flag.value)
        #expect(rig.saved?.owned == false)
    }

    @Test func lateClearStillSleepsAClosedLid() {
        let rig = Rig().started()
        rig.turnOn()
        rig.flag.writable = false
        rig.power.current.lidClosed = true
        rig.power.current.clamshellCausesSleep = true
        _ = rig.engine.setNormal()
        #expect(rig.sleeper.calls == 0)
        rig.flag.value = false   // the earlier pmset call landed late
        rig.engine.tick()
        #expect(rig.saved?.owned == false)
        #expect(rig.sleeper.calls == 1)
    }

    @Test func startFinishesAnUnconfirmedClear() {
        let saved = PersistedState(mode: .normal, owned: true, baseVersion: 4, bootSessionUUID: "boot-1", cleanExit: true)
        let rig = Rig(stored: .loaded(saved), flag: true).started()
        #expect(!rig.flag.value)
        #expect(rig.saved?.owned == false)
        #expect(rig.engine.state.baseVersion == 4)
    }

    @Test func oneFailedSaveDoesNotBlockForGood() {
        let rig = Rig().started()
        rig.store.failSaves = true
        #expect(rig.turnOn().outcome == .refused)
        rig.store.failSaves = false
        #expect(rig.turnOn().outcome == .ok)
    }

    @Test func restoringOutsideNormalModeIsRefused() {
        let rig = Rig().started()
        rig.turnOn()
        let reply = rig.engine.restoreForeignFlag()
        #expect(reply.outcome == .refused)
        #expect(reply.refusal == .notInNormalMode)
        #expect(rig.flag.value)
    }

    @Test func aForeignFlagThatStaysSetIsARefusal() {
        let rig = Rig(flag: true).started()
        rig.flag.writable = false
        let reply = rig.engine.restoreForeignFlag()
        #expect(reply.refusal == .restoreFailed)
        #expect(reply.state.foreignFlag)
    }

    @Test func aStopLeavesTheNoticeInTheFile() {
        let rig = Rig().started()
        rig.turnOn()
        rig.engine.terminate()
        #expect(rig.saved?.notice == .helperStopped)
    }

    @Test func baseVersionChangesOnlyWithModeOrLimit() {
        let rig = Rig().started()
        let start = rig.engine.state.baseVersion
        rig.engine.tick()
        rig.power.current.batteryPercent = 70
        rig.engine.tick()
        #expect(rig.engine.state.baseVersion == start)
        rig.turnOn()
        #expect(rig.engine.state.baseVersion > start)
    }
}

/// The engine on a real state.json in a temporary directory, holding what a version 1 helper left.
@Suite struct UpgradeTests {
    func directory(holding json: String) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("doppio-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        try Data(json.utf8).write(to: url.appendingPathComponent("state.json"))
        return url.path
    }

    func engine(_ directory: String, flag: MemoryFlag) -> HelperEngine {
        let clock = TestClock()
        let engine = HelperEngine(flag: flag, power: FixedPower(), sleeper: RecordingSleeper(),
                                  store: FileStateStore(directory: directory), bootSessionUUID: "boot-1", now: { clock.now })
        engine.pause = { _ in }
        return engine
    }

    func file(_ directory: String) throws -> String {
        try String(contentsOfFile: directory + "/state.json", encoding: .utf8)
    }

    /// The usual upgrade: make install stopped the version 1 helper ("pomocnik zatrzymany"). The first start reads
    /// the file (the base version stays 3; the unreadable path would make it 2) and rewrites it with codes.
    @Test func theFirstStartRewritesAVersion1File() throws {
        let directory = try directory(holding: Version1.helperStopped)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let flag = MemoryFlag()
        let engine = engine(directory, flag: flag)
        engine.start()
        #expect(engine.state.notice == .helperStopped)
        #expect(engine.state.baseVersion == 3)
        #expect(flag.writes.isEmpty)
        #expect(try file(directory) == #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","#
            + #""noticeCode":{"code":"helperStopped"},"owned":false}"#)
    }

    /// A version 1 helper that crashed in "no sleep": the crash recovery runs from the file (6 + 1), not the
    /// unreadable path (1 + 1).
    @Test func aCrashedVersion1FileIsRecoveredAsACrash() throws {
        let directory = try directory(holding: Version1.crashedInNoSleep)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let flag = MemoryFlag(true)
        let engine = engine(directory, flag: flag)
        engine.start()
        #expect(engine.state.mode == .normal)
        #expect(engine.state.notice == .helperCrashed)
        #expect(engine.state.baseVersion == 7)
        #expect(!flag.value)
        #expect(try file(directory) == #"{"baseVersion":7,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","#
            + #""noticeCode":{"code":"helperCrashed"},"owned":false}"#)
    }
}
