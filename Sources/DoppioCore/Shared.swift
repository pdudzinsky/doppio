import Foundation

/// Names shared by the app, the daemon and the installer.
public enum DoppioIDs {
    public static let helperMachService = "com.doppio.helper"
    public static let appBundleID = "com.doppio.app"
    /// Compared by hello. A new code needs no bump (an older peer reads it as unknown); a new meaning or parameter
    /// of a code does. Frozen across versions, so that each side reads the other as "other version" and not as
    /// "unreadable": the @objc selectors, replies as JSON Data, HelperReply's "outcome" and "state" with Outcome's
    /// raw values, and the required keys of HelperState and PowerSnapshot. New data goes under new optional keys.
    /// Protocol 1 was spoken only by builds from before the first release.
    public static let protocolVersion = 2
    public static let supportDirectory = "/Library/Application Support/Doppio"
    public static let logSubsystem = "com.doppio"
}

/// Exported by doppiod (root). Every reply is a JSON-encoded `HelperReply`.
@objc public protocol DoppioHelperXPC {
    func hello(_ protocolVersion: Int, reply: @escaping (Data) -> Void)
    /// Turns Stay Awake on, or changes its limit when it is already on.
    /// `durationSeconds` <= 0 means no limit.
    func setNoSleep(baseVersion: Int, durationSeconds: Double, reply: @escaping (Data) -> Void)
    func setNormal(_ reply: @escaping (Data) -> Void)
    /// Clears a SleepDisabled flag that another program set (Normal mode only).
    func restoreForeignFlag(_ reply: @escaping (Data) -> Void)
}

/// Exported by the app: the daemon pushes every state change (JSON-encoded `HelperState`).
@objc public protocol DoppioAppXPC {
    func stateDidChange(_ state: Data)
}

public struct PowerSnapshot: Codable, Equatable, Sendable {
    public var onBattery: Bool
    public var batteryPercent: Int?
    /// Minutes; only on battery and only when macOS has an estimate.
    public var timeToEmptyMinutes: Int?
    /// Low-battery warning or critical level reported by macOS.
    public var batteryWarning: Bool
    public var batteryTemperatureC: Double?
    /// OSThermalPressureLevel: 0 nominal, 1 moderate, 2 heavy, 3 trapping, 4 sleeping.
    public var thermalLevel: Int
    public var lidClosed: Bool
    public var clamshellCausesSleep: Bool

    public init(onBattery: Bool = false, batteryPercent: Int? = nil, timeToEmptyMinutes: Int? = nil,
                batteryWarning: Bool = false, batteryTemperatureC: Double? = nil, thermalLevel: Int = 0,
                lidClosed: Bool = false, clamshellCausesSleep: Bool = false) {
        self.onBattery = onBattery
        self.batteryPercent = batteryPercent
        self.timeToEmptyMinutes = timeToEmptyMinutes
        self.batteryWarning = batteryWarning
        self.batteryTemperatureC = batteryTemperatureC
        self.thermalLevel = thermalLevel
        self.lidClosed = lidClosed
        self.clamshellCausesSleep = clamshellCausesSleep
    }
}

public struct HelperState: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable { case normal, noSleep }

    public var mode: Mode
    public var deadline: Date?
    /// Changes only when the mode or the deadline changes; a stale value gets `conflict`.
    public var baseVersion: Int
    /// Why "no sleep" ended without the owner; the app words it.
    public var notice: Notice?
    /// SleepDisabled=1 set by another program.
    public var foreignFlag: Bool
    public var flagControlOK: Bool
    /// Why "no sleep" cannot be turned on now (Normal mode only).
    public var enableBlocker: EnableBlocker?
    public var power: PowerSnapshot

    /// Protocol 2 puts the codes under new keys: a decoder of version 1 sees them as absent, and this one
    /// never meets version 1's Polish text under them ("notice" and "enableBlocker" held it). An app of either
    /// version therefore decodes the other's whole state, and says "other version" rather than "unreadable".
    enum CodingKeys: String, CodingKey {
        case mode, deadline, baseVersion, foreignFlag, flagControlOK, power
        case notice = "noticeCode"
        case enableBlocker = "enableBlockerCode"
    }

    public init(mode: Mode, deadline: Date?, baseVersion: Int, notice: Notice?, foreignFlag: Bool,
                flagControlOK: Bool, enableBlocker: EnableBlocker?, power: PowerSnapshot) {
        self.mode = mode
        self.deadline = deadline
        self.baseVersion = baseVersion
        self.notice = notice
        self.foreignFlag = foreignFlag
        self.flagControlOK = flagControlOK
        self.enableBlocker = enableBlocker
        self.power = power
    }
}

public struct HelperReply: Codable, Equatable, Sendable {
    public enum Outcome: String, Codable, Sendable { case ok, conflict, refused, protocolMismatch }

    public var outcome: Outcome
    /// Why the helper refused (outcome .refused); nil otherwise. A new key ("refusal"): version 1 had "message".
    public var refusal: Refusal?
    public var state: HelperState

    public init(outcome: Outcome, refusal: Refusal? = nil, state: HelperState) {
        self.outcome = outcome
        self.refusal = refusal
        self.state = state
    }
}

/// JSON on the XPC wire and in state.json.
public enum Wire {
    /// Compact, with sorted keys: install.sh and uninstall.sh grep state.json for "owned":true / "owned":false.
    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    /// For XPC replies: an empty Data on failure decodes to nil on the other side.
    public static func data<T: Encodable>(_ value: T) -> Data {
        (try? encode(value)) ?? Data()
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: data)
    }
}
