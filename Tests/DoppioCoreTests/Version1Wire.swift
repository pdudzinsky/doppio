import Foundation
import Testing
@testable import DoppioCore

// Protocol 1 as it was: the bytes it wrote and replied, and its types as its decoder reads them. Protocol 2 must
// read the bytes (an upgrade never takes the unreadable path), and protocol 1's decoder must read protocol 2's
// (a downgrade neither; a mismatched pair says "other version", not "unreadable").

/// Bytes that protocol 1 wrote, frozen. Only builds from before the first release spoke it; their sources are not in
/// this repository. Each path was driven the way DaemonWordingTests drives it; the clock at 1_800_000_000.
/// NBSP is written \#u{00A0}, as version 1 put it before "%" and "min".
enum Version1 {
    struct StateFile: Sendable, CustomTestStringConvertible {
        let name: String
        let json: String
        /// The notice protocol 2 reads in it.
        let notice: HelperState.Notice?

        var testDescription: String { name }
    }

    static let stateFiles = [
        StateFile(name: "battery level", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: bateria 19\#u{00A0}%.","owned":false}"#,
                  notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20))),
        StateFile(name: "battery time left", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: zostało mniej niż 30\#u{00A0}min baterii.","owned":false}"#,
                  notice: .guardTrip(.batteryTimeLow(limitMinutes: 30))),
        StateFile(name: "critical battery", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: krytyczny poziom baterii.","owned":false}"#,
                  notice: .guardTrip(.batteryCritical)),
        StateFile(name: "battery temperature", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: wysoka temperatura baterii.","owned":false}"#,
                  notice: .guardTrip(.batteryHot(limitCelsius: 45))),
        // Thermal pressure, and heavy pressure with the lid closed for a minute: the same text.
        StateFile(name: "thermal pressure", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: wysoka temperatura.","owned":false}"#,
                  notice: .guardTrip(.overheated)),
        StateFile(name: "another program restored sleep", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: usypianie przywrócił inny program.","owned":false}"#,
                  notice: .restoredByAnotherProgram),
        StateFile(name: "restart", json: #"{"baseVersion":8,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: restart systemu.","owned":false}"#,
                  notice: .systemRestarted),
        StateFile(name: "crash", json: #"{"baseVersion":8,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: przerwany po awarii pomocnika.","owned":false}"#,
                  notice: .helperCrashed),
        StateFile(name: "lease", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: Doppio zamknięte.","owned":false}"#,
                  notice: .appGone),
        StateFile(name: "stopped", json: helperStopped, notice: .helperStopped),
        StateFile(name: "no notice", json: #"{"baseVersion":1,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":false}"#,
                  notice: nil),
        StateFile(name: "crashed in no sleep", json: crashedInNoSleep, notice: nil),
        StateFile(name: "unconfirmed clear", json: #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":true}"#,
                  notice: nil),
    ]

    /// SIGTERM in "no sleep": what `make install` leaves when it stops a version 1 helper.
    static let helperStopped = #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":true,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: pomocnik zatrzymany.","owned":false}"#

    /// "No sleep" with a limit, as a version 1 helper that crashed in it left the file.
    static let crashedInNoSleep = #"{"baseVersion":6,"bootSessionUUID":"boot-1","cleanExit":false,"deadline":1800003600,"mode":"noSleep","owned":true}"#

    /// A version 1 helper's state with a notice and a blocker, as pushed and inside every reply.
    static let state = #"{"baseVersion":3,"enableBlocker":"Bateria 19\#u{00A0}%: włączenie wymaga co najmniej 25\#u{00A0}%.","#
        + #""flagControlOK":true,"foreignFlag":false,"mode":"normal","notice":"Tryb bez uśpienia wyłączony: Doppio zamknięte.","#
        + #""power":{"batteryPercent":19,"batteryTemperatureC":30,"batteryWarning":false,"clamshellCausesSleep":false,"#
        + #""lidClosed":false,"onBattery":true,"thermalLevel":0,"timeToEmptyMinutes":200}}"#

    /// A version 1 helper's answer to a hello of another version (it never carries a message).
    static let mismatchReply = #"{"outcome":"protocolMismatch","state":"# + state + "}"

    /// A version 1 refusal: the reason as Polish text under "message".
    static let refusedReply = #"{"message":"Bateria 19\#u{00A0}%: włączenie wymaga co najmniej 25\#u{00A0}%.","#
        + #""outcome":"refused","state":"# + state + "}"

    /// Not sent by version 1, but within its format: a mismatch that also has a message.
    static let mismatchReplyWithMessage = #"{"message":"Pomocnik Doppio odmówił.","outcome":"protocolMismatch","state":"#
        + state + "}"

    /// The prefix of a version 1 file in Normal mode, without its notice and the closing brace.
    static let normalPrefix = #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":false"#

    /// Files version 1 could not read, each for a field start() relies on: protocol 2 must not read them either.
    static let unreadableFiles = [
        #"not json"#, "", #"[]"#, #""state""#, #"{}"#,
        // mode
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"owned":false}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"sleepy","owned":false}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":1,"owned":false}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":null,"owned":false}"#,
        // owned
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal"}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":"yes"}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":1}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":null}"#,
        // deadline
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":false,"deadline":"soon","mode":"noSleep","owned":true}"#,
        // baseVersion
        #"{"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":false}"#,
        #"{"baseVersion":"3","bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":false}"#,
        #"{"baseVersion":3.5,"bootSessionUUID":"boot-1","cleanExit":false,"mode":"normal","owned":false}"#,
        // bootSessionUUID
        #"{"baseVersion":3,"cleanExit":false,"mode":"normal","owned":false}"#,
        #"{"baseVersion":3,"bootSessionUUID":7,"cleanExit":false,"mode":"normal","owned":false}"#,
        // cleanExit
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","mode":"normal","owned":false}"#,
        #"{"baseVersion":3,"bootSessionUUID":"boot-1","cleanExit":"no","mode":"normal","owned":false}"#,
    ]
}

/// Protocol 1's types as its synthesized decoder reads them, Polish text in String fields; PowerSnapshot is
/// unchanged. They stand for an app or a helper of version 1.
enum V1Mode: String, Codable { case normal, noSleep }

struct V1PersistedState: Codable, Equatable {
    var mode: V1Mode
    var owned: Bool
    var deadline: Date?
    var baseVersion: Int
    var bootSessionUUID: String
    var cleanExit: Bool
    var notice: String?
}

struct V1HelperState: Codable, Equatable {
    var mode: V1Mode
    var deadline: Date?
    var baseVersion: Int
    var notice: String?
    var foreignFlag: Bool
    var flagControlOK: Bool
    var enableBlocker: String?
    var power: PowerSnapshot
}

struct V1HelperReply: Codable, Equatable {
    enum Outcome: String, Codable { case ok, conflict, refused, protocolMismatch }
    var outcome: Outcome
    var message: String?
    var state: V1HelperState
}

func bytes(_ json: String) -> Data { Data(json.utf8) }

extension PersistedState {
    /// The six fields start()'s recovery reads, as version 1 would read them.
    func hasSafetyFields(of v1: V1PersistedState) -> Bool {
        mode.rawValue == v1.mode.rawValue && owned == v1.owned && deadline == v1.deadline
            && baseVersion == v1.baseVersion && bootSessionUUID == v1.bootSessionUUID && cleanExit == v1.cleanExit
    }
}

@Suite struct Version1WireTests {
    @Test(arguments: Version1.stateFiles)
    func version1StateFilesReadWithTheSameSafetyFields(_ file: Version1.StateFile) throws {
        let v1 = try #require(Wire.decode(V1PersistedState.self, from: bytes(file.json)))
        let v2 = try #require(Wire.decode(PersistedState.self, from: bytes(file.json)))
        #expect(v2.hasSafetyFields(of: v1))
        #expect(v2.notice == file.notice)
        #expect(v1.notice.map(HelperState.Notice.init(version1:)) == file.notice)
    }

    @Test(arguments: Version1.unreadableFiles)
    func filesVersion1CouldNotReadStayUnreadable(_ json: String) {
        #expect(Wire.decode(V1PersistedState.self, from: bytes(json)) == nil)
        #expect(Wire.decode(PersistedState.self, from: bytes(json)) == nil)
    }

    /// The notice has no safety role: no value under either key makes a file unreadable. Version 1 failed on a
    /// notice of another type; protocol 2 reads such a file without a notice (the one intended difference).
    @Test func noNoticeValueMakesAFileUnreadable() throws {
        let odd = ["null", "5", "true", #""""#, #""text""#, "[]", "{}", #"{"a":1}"#, #"{"code":"helperStopped"}"#,
                   #"{"code":"fromTheFuture"}"#, #"{"code":"batteryLow"}"#, #"{"code":7}"#]
        let expected = try #require(Wire.decode(V1PersistedState.self, from: bytes(Version1.normalPrefix + "}")))
        for value in odd {
            for key in ["notice", "noticeCode"] {
                let json = Version1.normalPrefix + #","\#(key)":"# + value + "}"
                let state = try #require(Wire.decode(PersistedState.self, from: bytes(json)), "\(json)")
                #expect(state.hasSafetyFields(of: expected), "\(json)")
            }
        }
        // Version 1's own key: only its text counts, and only its own wording names a reason.
        func notice(_ value: String) -> HelperState.Notice? {
            Wire.decode(PersistedState.self, from: bytes(Version1.normalPrefix + #","notice":"# + value + "}"))?.notice
        }
        #expect(notice("null") == nil)
        #expect(notice("5") == nil && notice("{}") == nil && notice(#"{"code":"helperStopped"}"#) == nil)
        #expect(notice(#""""#) == .unknown && notice(#""text""#) == .unknown)
        #expect(Wire.decode(V1PersistedState.self, from: bytes(Version1.normalPrefix + #","notice":5}"#)) == nil)
        // Protocol 2's key: anything but a readable code is unknown, null is none.
        func code(_ value: String) -> HelperState.Notice? {
            Wire.decode(PersistedState.self, from: bytes(Version1.normalPrefix + #","noticeCode":"# + value + "}"))?.notice
        }
        #expect(code("null") == nil)
        #expect(code(#"{"code":"helperStopped"}"#) == .helperStopped)
        for value in odd.dropFirst() where value != #"{"code":"helperStopped"}"# { #expect(code(value) == .unknown, "\(value)") }
    }

    @Test func theCodeWinsOverVersion1Text() {
        let both = Version1.normalPrefix + #","notice":"Tryb bez uśpienia wyłączony: restart systemu.","#
            + #""noticeCode":{"code":"appGone"}}"#
        #expect(Wire.decode(PersistedState.self, from: bytes(both))?.notice == .appGone)
    }

    /// A new app and a helper of version 1 (an interrupted install, a stale app): the reply decodes whole, so
    /// the link says "other version". The Polish under the old keys is not read.
    @Test func thisAppReadsAVersion1HelpersReplies() throws {
        for json in [Version1.mismatchReply, Version1.mismatchReplyWithMessage] {
            let reply = try #require(Wire.decode(HelperReply.self, from: bytes(json)))
            #expect(reply.outcome == .protocolMismatch)
            #expect(reply.refusal == nil)
            #expect(reply.state.mode == .normal && reply.state.baseVersion == 3)
            #expect(reply.state.notice == nil && reply.state.enableBlocker == nil)
            #expect(reply.state.power == PowerSnapshot(onBattery: true, batteryPercent: 19, timeToEmptyMinutes: 200,
                                                       batteryTemperatureC: 30))
        }
        let refused = try #require(Wire.decode(HelperReply.self, from: bytes(Version1.refusedReply)))
        #expect(refused.outcome == .refused && refused.refusal == nil)
        let pushed = try #require(Wire.decode(HelperState.self, from: bytes(Version1.state)))
        #expect(pushed.notice == nil && pushed.enableBlocker == nil)
    }

    /// An app of version 1 and this helper: its decoder reads this helper's whole reply (the codes sit under new
    /// keys it ignores), so it says "other version" too.
    @Test func aVersion1AppReadsThisHelpersReplies() throws {
        let clock = TestClock()
        let power = FixedPower(PowerSnapshot(onBattery: true, batteryPercent: 80, timeToEmptyMinutes: 300))
        let engine = HelperEngine(flag: MemoryFlag(), power: power, sleeper: RecordingSleeper(), store: MemoryStore(),
                                  bootSessionUUID: "boot-1", now: { clock.now })
        engine.pause = { _ in }
        engine.start()
        _ = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: nil)
        engine.leaseExpired()
        power.current = PowerSnapshot(onBattery: true, batteryPercent: 19, timeToEmptyMinutes: 200)
        engine.tick()
        #expect(engine.state.notice == .appGone)
        #expect(engine.state.enableBlocker == .batteryBelowEnable(percent: 19, requiredPercent: 25))

        let mismatch = try #require(Wire.decode(V1HelperReply.self,
                                                from: Wire.data(HelperReply(outcome: .protocolMismatch, state: engine.state))))
        #expect(mismatch.outcome == .protocolMismatch)
        #expect(mismatch.message == nil && mismatch.state.notice == nil && mismatch.state.enableBlocker == nil)
        #expect(mismatch.state.baseVersion == engine.state.baseVersion)
        let refusal = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: nil)
        #expect(refusal.refusal == .blocked(.batteryBelowEnable(percent: 19, requiredPercent: 25)))
        let refused = try #require(Wire.decode(V1HelperReply.self, from: Wire.data(refusal)))
        #expect(refused.outcome == .refused && refused.message == nil)
        #expect(Wire.decode(V1HelperState.self, from: Wire.data(engine.state)) != nil)
    }
}
