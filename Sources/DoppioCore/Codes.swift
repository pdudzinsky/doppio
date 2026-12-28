import Foundation

// Protocol 2: the helper says why with codes, never with sentences; the app words them in its own language.

/// A guard's reason to end "no sleep" at once (Guards.tripReason), with the numbers the app's text needs:
/// the reading where the text shows one, and the threshold the guard applied. On the wire only inside a
/// Notice or an EnableBlocker, flattened into their record.
public enum GuardTrip: Equatable, Sendable {
    /// On battery below `limitPercent` (GuardLimits.minPercent).
    case batteryLow(percent: Int, limitPercent: Int)
    /// On battery, macOS estimates less than `limitMinutes` left (GuardLimits.minTimeToEmptyMinutes).
    case batteryTimeLow(limitMinutes: Int)
    /// macOS reports the low-battery warning or the critical level.
    case batteryCritical
    /// The battery at `limitCelsius` or more (GuardLimits.maxTemperatureC).
    case batteryHot(limitCelsius: Double)
    /// Thermal pressure trapping or worse, or heavy for GuardLimits.heavyHoldSeconds with the lid closed.
    case overheated
}

extension HelperState {
    /// Why "no sleep" ended without the owner. An expired limit leaves none.
    public enum Notice: Equatable, Sendable {
        case guardTrip(GuardTrip)
        /// The helper restarted after a crash in "no sleep", or found state.json unreadable with the flag set.
        case helperCrashed
        /// A new boot found "no sleep", or Doppio's flag, from the previous one.
        case systemRestarted
        /// SIGTERM: shutdown, `launchctl bootout`, a reinstall.
        case helperStopped
        /// No app with a matching hello for the lease (120 s).
        case appGone
        /// SleepDisabled went to 0 from outside while "no sleep" was on.
        case restoredByAnotherProgram
        /// A notice this build cannot read (a version 1 text outside the known set, a code of another build).
        /// The engine never sets it.
        case unknown
    }

    /// Why "no sleep" cannot be turned on now.
    public enum EnableBlocker: Equatable, Sendable {
        /// The state directory is untrusted, or the last save of state.json failed.
        case cannotSaveState
        /// SleepDisabled cannot be read, or pmset's write was not confirmed. Only in a refusal: the state's
        /// enableBlocker does not read the flag.
        case noFlagControl
        /// SleepDisabled=1 set by another program.
        case foreignFlag
        /// On battery below `requiredPercent` (GuardLimits.enablePercent).
        case batteryBelowEnable(percent: Int, requiredPercent: Int)
        /// A guard would end the mode at once.
        case guardTrip(GuardTrip)
        /// A blocker this build cannot read (a code of another build). Still blocks. The engine never sets it.
        case unknown
    }
}

extension HelperReply {
    /// Why the helper refused a command.
    public enum Refusal: Equatable, Sendable {
        /// setNoSleep with a limit under `minimumMinutes`.
        case limitTooShort(minimumMinutes: Int)
        /// setNoSleep in Normal mode: what blocks it, read with the flag, or a save or pmset write that failed
        /// while turning it on.
        case blocked(HelperState.EnableBlocker)
        /// restoreForeignFlag outside Normal mode.
        case notInNormalMode
        /// restoreForeignFlag: SleepDisabled stayed 1 after three attempts.
        case restoreFailed
    }
}

// MARK: - JSON: {"code":"batteryLow","limitPercent":20,"percent":19}

/// One code and its parameters. Nested cases are flattened: every code names one case at any level.
/// Decoding never fails because of a code: a code or a parameter this build cannot read becomes `unknown`,
/// so the state's mode, deadline and flags always reach the app, and state.json never turns unreadable.
struct CodeRecord: Codable, Equatable {
    var code: String
    var percent: Int?
    var limitPercent: Int?
    var requiredPercent: Int?
    var limitMinutes: Int?
    var limitCelsius: Double?
    var minimumMinutes: Int?

    init(_ code: String, percent: Int? = nil, limitPercent: Int? = nil, requiredPercent: Int? = nil,
         limitMinutes: Int? = nil, limitCelsius: Double? = nil, minimumMinutes: Int? = nil) {
        self.code = code
        self.percent = percent
        self.limitPercent = limitPercent
        self.requiredPercent = requiredPercent
        self.limitMinutes = limitMinutes
        self.limitCelsius = limitCelsius
        self.minimumMinutes = minimumMinutes
    }
}

extension GuardTrip {
    var record: CodeRecord {
        switch self {
        case .batteryLow(let percent, let limit): CodeRecord("batteryLow", percent: percent, limitPercent: limit)
        case .batteryTimeLow(let limit): CodeRecord("batteryTimeLow", limitMinutes: limit)
        case .batteryCritical: CodeRecord("batteryCritical")
        case .batteryHot(let limit): CodeRecord("batteryHot", limitCelsius: limit)
        case .overheated: CodeRecord("overheated")
        }
    }

    /// Nil: another code, or a parameter is missing.
    init?(_ r: CodeRecord) {
        switch r.code {
        case "batteryLow":
            guard let percent = r.percent, let limit = r.limitPercent else { return nil }
            self = .batteryLow(percent: percent, limitPercent: limit)
        case "batteryTimeLow":
            guard let limit = r.limitMinutes else { return nil }
            self = .batteryTimeLow(limitMinutes: limit)
        case "batteryCritical": self = .batteryCritical
        case "batteryHot":
            guard let limit = r.limitCelsius else { return nil }
            self = .batteryHot(limitCelsius: limit)
        case "overheated": self = .overheated
        default: return nil
        }
    }
}

extension HelperState.Notice: Codable {
    var record: CodeRecord {
        switch self {
        case .guardTrip(let trip): trip.record
        case .helperCrashed: CodeRecord("helperCrashed")
        case .systemRestarted: CodeRecord("systemRestarted")
        case .helperStopped: CodeRecord("helperStopped")
        case .appGone: CodeRecord("appGone")
        case .restoredByAnotherProgram: CodeRecord("restoredByAnotherProgram")
        case .unknown: CodeRecord("unknown")
        }
    }

    init?(_ r: CodeRecord) {
        switch r.code {
        case "helperCrashed": self = .helperCrashed
        case "systemRestarted": self = .systemRestarted
        case "helperStopped": self = .helperStopped
        case "appGone": self = .appGone
        case "restoredByAnotherProgram": self = .restoredByAnotherProgram
        case "unknown": self = .unknown
        default:
            guard let trip = GuardTrip(r) else { return nil }
            self = .guardTrip(trip)
        }
    }

    /// Never throws: a notice this build cannot read is `.unknown`. It lives in state.json, which must never
    /// become unreadable (the safety path) because of it.
    public init(from decoder: Decoder) throws {
        self = (try? CodeRecord(from: decoder)).flatMap(Self.init) ?? .unknown
    }

    public func encode(to encoder: Encoder) throws { try record.encode(to: encoder) }

    /// A notice that a version 1 helper left in state.json as Polish text: "Tryb bez uśpienia wyłączony:
    /// <reason>." (version 1's Engine.restore, Engine.tick and Guards.tripReason). Anything else is `.unknown`.
    /// The texts and thresholds are version 1's, frozen: later changes to GuardLimits must not change this table.
    /// The first start of a version 2 helper rewrites state.json with codes.
    init(version1 text: String) {
        let prefix = "Tryb bez uśpienia wyłączony: "
        guard text.hasPrefix(prefix), text.hasSuffix(".") else { self = .unknown; return }
        let reason = String(text.dropFirst(prefix.count).dropLast())
        switch reason {
        case "przerwany po awarii pomocnika": self = .helperCrashed
        case "restart systemu": self = .systemRestarted
        case "pomocnik zatrzymany": self = .helperStopped
        case "Doppio zamknięte": self = .appGone
        case "usypianie przywrócił inny program": self = .restoredByAnotherProgram
        case "wysoka temperatura": self = .guardTrip(.overheated)
        case "wysoka temperatura baterii": self = .guardTrip(.batteryHot(limitCelsius: 45))
        case "krytyczny poziom baterii": self = .guardTrip(.batteryCritical)
        case "zostało mniej niż 30\u{00A0}min baterii": self = .guardTrip(.batteryTimeLow(limitMinutes: 30))
        default:
            let digits = reason.dropFirst("bateria ".count).dropLast("\u{00A0}%".count)
            if reason.hasPrefix("bateria "), reason.hasSuffix("\u{00A0}%"), let percent = Int(digits) {
                self = .guardTrip(.batteryLow(percent: percent, limitPercent: 20))
            } else {
                self = .unknown
            }
        }
    }
}

extension HelperState.EnableBlocker: Codable {
    var record: CodeRecord {
        switch self {
        case .cannotSaveState: CodeRecord("cannotSaveState")
        case .noFlagControl: CodeRecord("noFlagControl")
        case .foreignFlag: CodeRecord("foreignFlag")
        case .batteryBelowEnable(let percent, let required):
            CodeRecord("batteryBelowEnable", percent: percent, requiredPercent: required)
        case .guardTrip(let trip): trip.record
        case .unknown: CodeRecord("unknown")
        }
    }

    init?(_ r: CodeRecord) {
        switch r.code {
        case "cannotSaveState": self = .cannotSaveState
        case "noFlagControl": self = .noFlagControl
        case "foreignFlag": self = .foreignFlag
        case "unknown": self = .unknown
        case "batteryBelowEnable":
            guard let percent = r.percent, let required = r.requiredPercent else { return nil }
            self = .batteryBelowEnable(percent: percent, requiredPercent: required)
        default:
            guard let trip = GuardTrip(r) else { return nil }
            self = .guardTrip(trip)
        }
    }

    /// Never throws: an unreadable blocker is `.unknown`, which still blocks.
    public init(from decoder: Decoder) throws {
        self = (try? CodeRecord(from: decoder)).flatMap(Self.init) ?? .unknown
    }

    public func encode(to encoder: Encoder) throws { try record.encode(to: encoder) }
}

extension HelperReply.Refusal: Codable {
    var record: CodeRecord {
        switch self {
        case .limitTooShort(let minutes): CodeRecord("limitTooShort", minimumMinutes: minutes)
        case .blocked(let blocker): blocker.record
        case .notInNormalMode: CodeRecord("notInNormalMode")
        case .restoreFailed: CodeRecord("restoreFailed")
        }
    }

    init?(_ r: CodeRecord) {
        switch r.code {
        case "limitTooShort":
            guard let minutes = r.minimumMinutes else { return nil }
            self = .limitTooShort(minimumMinutes: minutes)
        case "notInNormalMode": self = .notInNormalMode
        case "restoreFailed": self = .restoreFailed
        default:
            guard let blocker = HelperState.EnableBlocker(r) else { return nil }
            self = .blocked(blocker)
        }
    }

    /// Never throws: an unreadable refusal is `.blocked(.unknown)` ("refused", reason not named).
    public init(from decoder: Decoder) throws {
        self = (try? CodeRecord(from: decoder)).flatMap(Self.init) ?? .blocked(.unknown)
    }

    public func encode(to encoder: Encoder) throws { try record.encode(to: encoder) }
}
