import Foundation
import Testing
@testable import DoppioCore

/// One sample of every case, nested cases included, with its JSON. The JSON pins the code names and parameter
/// keys: changing one is a protocol change (DoppioIDs.protocolVersion), adding one is not.
enum CodeSamples {
    static let trips: [(GuardTrip, String)] = [
        (.batteryLow(percent: 19, limitPercent: 20), #"{"code":"batteryLow","limitPercent":20,"percent":19}"#),
        (.batteryTimeLow(limitMinutes: 30), #"{"code":"batteryTimeLow","limitMinutes":30}"#),
        (.batteryCritical, #"{"code":"batteryCritical"}"#),
        (.batteryHot(limitCelsius: 45), #"{"code":"batteryHot","limitCelsius":45}"#),
        (.overheated, #"{"code":"overheated"}"#),
    ]

    static let notices: [(HelperState.Notice, String)] = trips.map { (.guardTrip($0.0), $0.1) } + [
        (.helperCrashed, #"{"code":"helperCrashed"}"#),
        (.systemRestarted, #"{"code":"systemRestarted"}"#),
        (.helperStopped, #"{"code":"helperStopped"}"#),
        (.appGone, #"{"code":"appGone"}"#),
        (.restoredByAnotherProgram, #"{"code":"restoredByAnotherProgram"}"#),
        (.unknown, #"{"code":"unknown"}"#),
    ]

    static let blockers: [(HelperState.EnableBlocker, String)] = [
        (.cannotSaveState, #"{"code":"cannotSaveState"}"#),
        (.noFlagControl, #"{"code":"noFlagControl"}"#),
        (.foreignFlag, #"{"code":"foreignFlag"}"#),
        (.batteryBelowEnable(percent: 22, requiredPercent: 25), #"{"code":"batteryBelowEnable","percent":22,"requiredPercent":25}"#),
        (.unknown, #"{"code":"unknown"}"#),
    ] + trips.map { (.guardTrip($0.0), $0.1) }

    /// A blocked refusal is its blocker's record: flattened, as every nested case.
    static let refusals: [(HelperReply.Refusal, String)] = [
        (.limitTooShort(minimumMinutes: 1), #"{"code":"limitTooShort","minimumMinutes":1}"#),
        (.notInNormalMode, #"{"code":"notInNormalMode"}"#),
        (.restoreFailed, #"{"code":"restoreFailed"}"#),
    ] + blockers.map { (.blocked($0.0), $0.1) }

    /// What a decoder of this build cannot read as a code: each must decode to unknown, never fail.
    static let unreadable = ["5", #""text""#, "[]", "{}", #"{"code":"fromTheFuture"}"#, #"{"code":"batteryLow"}"#,
                             #"{"code":7}"#, "true", #"{"code":"batteryLow","limitPercent":20,"percent":"19"}"#]
}

func json<T: Encodable>(_ value: T) throws -> String { String(decoding: try Wire.encode(value), as: UTF8.self) }

@Suite struct CodesTests {
    typealias S = CodeSamples

    /// The switches have no default: a new case does not compile here until it is handled, and the count does
    /// not match until it has a sample.
    @Test func everyCaseHasASample() {
        var trips = Set<String>()
        for (trip, _) in S.trips {
            switch trip {
            case .batteryLow: trips.insert("batteryLow")
            case .batteryTimeLow: trips.insert("batteryTimeLow")
            case .batteryCritical: trips.insert("batteryCritical")
            case .batteryHot: trips.insert("batteryHot")
            case .overheated: trips.insert("overheated")
            }
        }
        #expect(trips.count == 5)
        var notices = Set<String>()
        for (notice, _) in S.notices {
            switch notice {
            case .guardTrip(let trip): notices.insert("guardTrip.\(trip.record.code)")
            case .helperCrashed: notices.insert("helperCrashed")
            case .systemRestarted: notices.insert("systemRestarted")
            case .helperStopped: notices.insert("helperStopped")
            case .appGone: notices.insert("appGone")
            case .restoredByAnotherProgram: notices.insert("restoredByAnotherProgram")
            case .unknown: notices.insert("unknown")
            }
        }
        #expect(notices.count == 11)
        var blockers = Set<String>()
        for (blocker, _) in S.blockers {
            switch blocker {
            case .cannotSaveState: blockers.insert("cannotSaveState")
            case .noFlagControl: blockers.insert("noFlagControl")
            case .foreignFlag: blockers.insert("foreignFlag")
            case .batteryBelowEnable: blockers.insert("batteryBelowEnable")
            case .guardTrip(let trip): blockers.insert("guardTrip.\(trip.record.code)")
            case .unknown: blockers.insert("unknown")
            }
        }
        #expect(blockers.count == 10)
        var refusals = Set<String>()
        for (refusal, _) in S.refusals {
            switch refusal {
            case .limitTooShort: refusals.insert("limitTooShort")
            case .blocked(let blocker): refusals.insert("blocked.\(blocker.record.code)")
            case .notInNormalMode: refusals.insert("notInNormalMode")
            case .restoreFailed: refusals.insert("restoreFailed")
            }
        }
        #expect(refusals.count == 13)
    }

    @Test func everyCodeHasItsGoldenJSONAndRoundTrips() throws {
        for (notice, golden) in S.notices {
            #expect(try json(notice) == golden)
            #expect(Wire.decode(HelperState.Notice.self, from: bytes(golden)) == notice)
        }
        for (blocker, golden) in S.blockers {
            #expect(try json(blocker) == golden)
            #expect(Wire.decode(HelperState.EnableBlocker.self, from: bytes(golden)) == blocker)
        }
        for (refusal, golden) in S.refusals {
            #expect(try json(refusal) == golden)
            #expect(Wire.decode(HelperReply.Refusal.self, from: bytes(golden)) == refusal)
        }
    }

    /// 18 names, one per case at any level; pinned with the protocol version that introduced them.
    @Test func theCodesAreDistinctNames() {
        let codes = S.notices.map(\.0.record.code) + S.blockers.map(\.0.record.code) + S.refusals.map(\.0.record.code)
        #expect(Set(codes) == ["appGone", "batteryBelowEnable", "batteryCritical", "batteryHot", "batteryLow",
                               "batteryTimeLow", "cannotSaveState", "foreignFlag", "helperCrashed", "helperStopped",
                               "limitTooShort", "noFlagControl", "notInNormalMode", "overheated", "restoreFailed",
                               "restoredByAnotherProgram", "systemRestarted", "unknown"])
        #expect(Set(S.notices.map(\.0.record.code)).count == S.notices.count)
        #expect(Set(S.blockers.map(\.0.record.code)).count == S.blockers.count)
        #expect(Set(S.refusals.map(\.0.record.code)).count == S.refusals.count)
        #expect(DoppioIDs.protocolVersion == 2)
    }

    /// An unreadable code is unknown, never an error: a push or a reply always reaches the app with its mode,
    /// and an unknown blocker still blocks.
    @Test(arguments: CodeSamples.unreadable)
    func unknownCodesDecodeAsUnknown(_ value: String) {
        #expect(Wire.decode(HelperState.Notice.self, from: bytes(value)) == .unknown)
        #expect(Wire.decode(HelperState.EnableBlocker.self, from: bytes(value)) == .unknown)
        #expect(Wire.decode(HelperReply.Refusal.self, from: bytes(value)) == .blocked(.unknown))
    }

    /// A code of another level is not read as one of this level.
    @Test func codesOfAnotherLevelAreUnknown() {
        #expect(Wire.decode(HelperState.Notice.self, from: bytes(#"{"code":"foreignFlag"}"#)) == .unknown)
        #expect(Wire.decode(HelperState.Notice.self, from: bytes(#"{"code":"limitTooShort","minimumMinutes":1}"#)) == .unknown)
        #expect(Wire.decode(HelperState.EnableBlocker.self, from: bytes(#"{"code":"helperCrashed"}"#)) == .unknown)
        #expect(Wire.decode(HelperReply.Refusal.self, from: bytes(#"{"code":"appGone"}"#)) == .blocked(.unknown))
    }

    /// A parameter added later (a new optional key) does not hide the code from this build.
    @Test func unknownParametersAreIgnored() {
        #expect(Wire.decode(HelperState.Notice.self, from: bytes(#"{"code":"appGone","seconds":120}"#)) == .appGone)
        #expect(Wire.decode(HelperState.EnableBlocker.self,
                            from: bytes(#"{"code":"batteryHot","celsius":47.5,"limitCelsius":45}"#))
                == .guardTrip(.batteryHot(limitCelsius: 45)))
    }

    static let power = #""power":{"batteryWarning":false,"clamshellCausesSleep":false,"lidClosed":false,"onBattery":false,"thermalLevel":0}"#

    @Test func aStateWithCodesFromTheFutureKeepsItsMode() throws {
        let future = #"{"baseVersion":3,"enableBlockerCode":{"code":"fromTheFuture"},"flagControlOK":true,"foreignFlag":false,"#
            + #""mode":"noSleep","noticeCode":{"code":"fromTheFuture","x":1},"# + Self.power + "}"
        let state = try #require(Wire.decode(HelperState.self, from: bytes(future)))
        #expect(state.mode == .noSleep && state.baseVersion == 3)
        #expect(state.notice == .unknown && state.enableBlocker == .unknown)
        let reply = #"{"outcome":"refused","refusal":{"code":"fromTheFuture"},"state":"# + future + "}"
        #expect(Wire.decode(HelperReply.self, from: bytes(reply))?.refusal == .blocked(.unknown))
    }

    @Test func nullCodesAreAbsent() throws {
        let nulls = #"{"baseVersion":3,"enableBlockerCode":null,"flagControlOK":true,"foreignFlag":false,"mode":"normal","#
            + #""noticeCode":null,"# + Self.power + "}"
        let state = try #require(Wire.decode(HelperState.self, from: bytes(nulls)))
        #expect(state.notice == nil && state.enableBlocker == nil)
        let reply = #"{"outcome":"refused","refusal":null,"state":"# + nulls + "}"
        #expect(try #require(Wire.decode(HelperReply.self, from: bytes(reply))).refusal == nil)
    }

    /// The keys of protocol 2: new ones, never version 1's "notice", "enableBlocker" or "message".
    @Test func aWholeReplyInProtocol2() throws {
        let state = HelperState(mode: .normal, deadline: nil, baseVersion: 3, notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)),
                                foreignFlag: false, flagControlOK: true,
                                enableBlocker: .batteryBelowEnable(percent: 19, requiredPercent: 25),
                                power: PowerSnapshot(onBattery: true, batteryPercent: 19))
        let reply = HelperReply(outcome: .refused, refusal: .blocked(.batteryBelowEnable(percent: 19, requiredPercent: 25)),
                                state: state)
        let golden = #"{"outcome":"refused","refusal":{"code":"batteryBelowEnable","percent":19,"requiredPercent":25},"#
            + #""state":{"baseVersion":3,"enableBlockerCode":{"code":"batteryBelowEnable","percent":19,"requiredPercent":25},"#
            + #""flagControlOK":true,"foreignFlag":false,"mode":"normal","noticeCode":{"code":"batteryLow","limitPercent":20,"#
            + #""percent":19},"power":{"batteryPercent":19,"batteryWarning":false,"clamshellCausesSleep":false,"#
            + #""lidClosed":false,"onBattery":true,"thermalLevel":0}}}"#
        #expect(try json(reply) == golden)
        #expect(Wire.decode(HelperReply.self, from: bytes(golden)) == reply)
        #expect(try json(HelperReply(outcome: .ok, state: state)).contains(#""refusal""#) == false)
    }

    @Test(arguments: [
        ("Tryb bez uśpienia wyłączony: bateria 19\u{00A0}%.", HelperState.Notice.guardTrip(.batteryLow(percent: 19, limitPercent: 20))),
        ("Tryb bez uśpienia wyłączony: bateria 0\u{00A0}%.", .guardTrip(.batteryLow(percent: 0, limitPercent: 20))),
        ("Tryb bez uśpienia wyłączony: zostało mniej niż 30\u{00A0}min baterii.", .guardTrip(.batteryTimeLow(limitMinutes: 30))),
        ("Tryb bez uśpienia wyłączony: krytyczny poziom baterii.", .guardTrip(.batteryCritical)),
        ("Tryb bez uśpienia wyłączony: wysoka temperatura baterii.", .guardTrip(.batteryHot(limitCelsius: 45))),
        ("Tryb bez uśpienia wyłączony: wysoka temperatura.", .guardTrip(.overheated)),
        ("Tryb bez uśpienia wyłączony: przerwany po awarii pomocnika.", .helperCrashed),
        ("Tryb bez uśpienia wyłączony: restart systemu.", .systemRestarted),
        ("Tryb bez uśpienia wyłączony: pomocnik zatrzymany.", .helperStopped),
        ("Tryb bez uśpienia wyłączony: Doppio zamknięte.", .appGone),
        ("Tryb bez uśpienia wyłączony: usypianie przywrócił inny program.", .restoredByAnotherProgram),
        // Not version 1's wording: a reason it never wrote, a plain space before "%", a missing full stop.
        ("Tryb bez uśpienia wyłączony: bateria x\u{00A0}%.", .unknown),
        ("Tryb bez uśpienia wyłączony: bateria 19 %.", .unknown),
        ("Tryb bez uśpienia wyłączony: restart systemu", .unknown),
        ("Tryb bez uśpienia wyłączony: awaria pomocnika.", .unknown),
        ("Coś zupełnie innego.", .unknown),
        ("", .unknown),
    ])
    func version1NoticeTexts(_ example: (String, HelperState.Notice)) {
        #expect(HelperState.Notice(version1: example.0) == example.1)
    }
}
