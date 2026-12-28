import Foundation

public protocol FlagControl: AnyObject {
    /// SleepDisabled now; nil when it cannot be read.
    func readSleepDisabled() -> Bool?
    /// `pmset -a disablesleep 1|0`; true when the command succeeded.
    func writeSleepDisabled(_ on: Bool) -> Bool
}

public protocol PowerReading: AnyObject {
    func snapshot() -> PowerSnapshot
}

public protocol SystemSleeping: AnyObject {
    /// Explicit sleep for the lid-closed rule; true when macOS accepted it.
    func sleepNow() -> Bool
}

public enum StoreLoad: Equatable {
    case missing
    case unreadable
    case loaded(PersistedState)
}

public protocol StateStoring: AnyObject {
    func load() -> StoreLoad
    func save(_ state: PersistedState) throws
}

/// What doppiod keeps in state.json.
public struct PersistedState: Codable, Equatable, Sendable {
    public var mode: HelperState.Mode
    /// Doppio set SleepDisabled=1. Written to disk before pmset runs.
    public var owned: Bool
    public var deadline: Date?
    public var baseVersion: Int
    public var bootSessionUUID: String
    /// Written only by a clean stop (SIGTERM). Starting without it in Stay Awake means a crash.
    public var cleanExit: Bool
    public var notice: HelperState.Notice?

    public init(mode: HelperState.Mode = .normal, owned: Bool = false, deadline: Date? = nil, baseVersion: Int = 1,
                bootSessionUUID: String, cleanExit: Bool = false, notice: HelperState.Notice? = nil) {
        self.mode = mode
        self.owned = owned
        self.deadline = deadline
        self.baseVersion = baseVersion
        self.bootSessionUUID = bootSessionUUID
        self.cleanExit = cleanExit
        self.notice = notice
    }
}

/// The daemon's logic without root or IOKit: everything it touches comes in through protocols.
/// Not thread-safe: call it from one queue.
public final class HelperEngine {
    public private(set) var persisted: PersistedState
    public private(set) var foreignFlag = false
    public private(set) var flagControlOK = true
    public private(set) var power = PowerSnapshot()
    public var onChange: ((HelperState) -> Void)?
    public var log: (String) -> Void = { _ in }
    /// Pause between pmset read-backs; tests replace it with a no-op.
    public var pause: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }

    private let flag: FlagControl
    private let powerReader: PowerReading
    private let sleeper: SystemSleeping
    private let store: StateStoring
    private let bootSessionUUID: String
    private let now: () -> Date
    private var heavySince: Date?
    private var lastSent: HelperState?
    private var directorySafe = true
    private var lastSaveOK = true

    public init(flag: FlagControl, power: PowerReading, sleeper: SystemSleeping, store: StateStoring,
                bootSessionUUID: String, now: @escaping () -> Date = Date.init) {
        self.flag = flag
        self.powerReader = power
        self.sleeper = sleeper
        self.store = store
        self.bootSessionUUID = bootSessionUUID
        self.now = now
        self.persisted = PersistedState(bootSessionUUID: bootSessionUUID)
    }

    public var state: HelperState {
        HelperState(mode: persisted.mode, deadline: persisted.deadline, baseVersion: persisted.baseVersion,
                    notice: persisted.notice, foreignFlag: foreignFlag, flagControlOK: flagControlOK,
                    enableBlocker: persisted.mode == .normal ? blocker() : nil, power: power)
    }

    // MARK: Start and stop

    /// Runs once, before the daemon accepts connections: recovery after a crash or a restart.
    public func start() {
        power = powerReader.snapshot()
        switch store.load() {
        case .missing:
            persisted = PersistedState(bootSessionUUID: bootSessionUUID)
        case .unreadable:
            // Treated as owned: a flag we may have set must not outlive a broken state file.
            log("state.json unreadable: back to Normal")
            persisted = PersistedState(mode: .noSleep, owned: true, bootSessionUUID: bootSessionUUID)
            restore(notice: flag.readSleepDisabled() == true ? .helperCrashed : nil)
        case .loaded(let saved):
            persisted = saved
            if saved.bootSessionUUID != bootSessionUUID {
                // The flag survives a restart; a new boot always starts in Normal.
                if saved.mode == .noSleep || saved.owned { restore(notice: .systemRestarted) }
            } else if saved.mode == .noSleep && !saved.cleanExit {
                restore(notice: .helperCrashed)
            } else if saved.mode == .noSleep, let deadline = saved.deadline, deadline <= now() {
                restore(notice: nil)
            } else if saved.mode == .normal && saved.owned {
                // An earlier clear was never confirmed (for example at SIGTERM): finish it now.
                restore(notice: nil)
            }
        }
        persisted.bootSessionUUID = bootSessionUUID
        persisted.cleanExit = false
        save()
        refreshForeignFlag(current: flag.readSleepDisabled())
        publish(force: true)
    }

    /// SIGTERM (shutdown, bootout): clears our flag, without the lid-closed rule.
    public func terminate() {
        if persisted.mode == .noSleep || persisted.owned { restore(notice: .helperStopped, lidRule: false) }
        persisted.cleanExit = true
        save()
    }

    /// The state directory cannot be trusted: Stay Awake stays unavailable.
    public func failClosed(_ why: String) {
        log("fail closed: \(why)")
        directorySafe = false
    }

    // MARK: Commands from the app

    public func setNoSleep(baseVersion: Int, duration: TimeInterval?) -> HelperReply {
        if let duration, duration < 60 { return reply(.refused, .limitTooShort(minimumMinutes: 1)) }
        guard baseVersion == persisted.baseVersion else { return reply(.conflict) }
        let t = now()
        if persisted.mode == .noSleep {
            persisted.deadline = duration.map { t.addingTimeInterval($0) }
            persisted.baseVersion += 1
            save()
            publish()
            return reply(.ok)
        }
        power = powerReader.snapshot()
        if let why = blocker(readFlag: true) {
            publish()
            return reply(.refused, .blocked(why))
        }
        // Intent and ownership reach the disk before pmset runs.
        let before = persisted
        persisted.mode = .noSleep
        persisted.owned = true
        persisted.deadline = duration.map { t.addingTimeInterval($0) }
        persisted.baseVersion += 1
        persisted.notice = nil
        guard save() else {
            persisted = before
            publish()
            return reply(.refused, .blocked(.cannotSaveState))
        }
        guard setFlag(true, attempts: 1) else {
            restore(notice: nil, lidRule: false)
            publish()
            return reply(.refused, .blocked(.noFlagControl))
        }
        foreignFlag = false
        log("no-sleep on, deadline: \(persisted.deadline.map { "\($0)" } ?? "none")")
        publish()
        return reply(.ok)
    }

    public func setNormal() -> HelperReply {
        if persisted.mode == .noSleep || persisted.owned { restore(notice: nil) }
        if persisted.notice != nil {
            persisted.notice = nil
            save()
        }
        publish()
        return reply(.ok)
    }

    public func restoreForeignFlag() -> HelperReply {
        guard persisted.mode == .normal else { return reply(.refused, .notInNormalMode) }
        if flag.readSleepDisabled() == true, !persisted.owned, !setFlag(false, attempts: 3) {
            publish()
            return reply(.refused, .restoreFailed)
        }
        foreignFlag = false
        publish()
        return reply(.ok)
    }

    // MARK: Events

    /// Every 30 s, at the deadline, and on power, thermal and pmset notifications.
    public func tick() {
        let t = now()
        power = powerReader.snapshot()
        if power.thermalLevel >= GuardLimits.thermalHeavy {
            if heavySince == nil { heavySince = t }
        } else {
            heavySince = nil
        }
        let current = flag.readSleepDisabled()
        if persisted.mode == .noSleep {
            if let deadline = persisted.deadline, deadline <= t {
                log("deadline reached")
                restore(notice: nil)
            } else if current == false {
                log("SleepDisabled cleared from outside")
                persisted.mode = .normal
                persisted.deadline = nil
                persisted.owned = false
                persisted.baseVersion += 1
                persisted.notice = .restoredByAnotherProgram
                save()
                lidClosedRule()
            } else if let trip = Guards.tripReason(power, heavySince: heavySince, now: t) {
                log("guard: \(trip)")
                restore(notice: .guardTrip(trip))
            }
        } else if persisted.owned {
            // An earlier clear was not confirmed. Only a definite "off" ends ownership:
            // a flag that cannot be read may still be ours and still set.
            if current == false {
                persisted.owned = false
                save()
                lidClosedRule()
            } else {
                restore(notice: nil)
            }
        }
        if !lastSaveOK { save() }   // the disk may have recovered
        refreshForeignFlag(current: flag.readSleepDisabled())
        publish()
    }

    /// The app has been gone for 120 s (quit without returning to Normal, crash, moved to the Trash).
    public func leaseExpired() {
        guard persisted.mode == .noSleep else { return }
        log("no app for 120 s")
        restore(notice: .appGone)
        publish()
    }

    // MARK: Internals

    private func restore(notice: HelperState.Notice?, lidRule: Bool = true) {
        let wasNoSleep = persisted.mode == .noSleep
        let hadFlag = persisted.owned
        heavySince = nil
        if wasNoSleep {
            persisted.mode = .normal
            persisted.deadline = nil
            persisted.baseVersion += 1
            if let notice { persisted.notice = notice }
            save()
        }
        if hadFlag {
            if flag.readSleepDisabled() == false || setFlag(false, attempts: 3) {
                persisted.owned = false
                save()
            } else {
                log("SleepDisabled not cleared; the next tick tries again")
            }
        }
        if lidRule && (wasNoSleep || hadFlag) && !persisted.owned { lidClosedRule() }
    }

    /// Clearing the flag with the lid closed does not put the Mac to sleep by itself.
    private func lidClosedRule() {
        for attempt in 0..<3 {
            let p = powerReader.snapshot()
            guard p.lidClosed else { return }
            if p.clamshellCausesSleep {
                log("lid closed: explicit sleep")
                if !sleeper.sleepNow() { log("explicit sleep refused") }
                return
            }
            if attempt < 2 { pause(0.5) }   // the property can lag behind the flag
        }
    }

    private func setFlag(_ on: Bool, attempts: Int) -> Bool {
        for attempt in 1...max(1, attempts) {
            if !flag.writeSleepDisabled(on) { log("pmset disablesleep \(on ? 1 : 0) failed (attempt \(attempt))") }
            for check in 0..<4 {
                if flag.readSleepDisabled() == on {
                    flagControlOK = true
                    return true
                }
                if check < 3 { pause(0.5) }
            }
        }
        flagControlOK = false
        return false
    }

    private func blocker(readFlag: Bool = false) -> HelperState.EnableBlocker? {
        if readFlag && !lastSaveOK { save() }   // one failed save must not block the mode for good
        if !directorySafe || !lastSaveOK { return .cannotSaveState }
        if readFlag {
            switch flag.readSleepDisabled() {
            case nil: return .noFlagControl
            case .some(let on): foreignFlag = on && !persisted.owned
            }
        }
        if foreignFlag { return .foreignFlag }
        return Guards.enableBlocker(power, now: now())
    }

    private func refreshForeignFlag(current: Bool?) {
        foreignFlag = persisted.mode == .normal && !persisted.owned && current == true
    }

    @discardableResult
    private func save() -> Bool {
        do {
            try store.save(persisted)
            lastSaveOK = true
            return true
        } catch {
            lastSaveOK = false
            log("state.json not saved: \(error)")
            return false
        }
    }

    private func publish(force: Bool = false) {
        let s = state
        guard force || s != lastSent else { return }
        lastSent = s
        onChange?(s)
    }

    private func reply(_ outcome: HelperReply.Outcome, _ refusal: HelperReply.Refusal? = nil) -> HelperReply {
        HelperReply(outcome: outcome, refusal: refusal, state: state)
    }
}

extension PersistedState {
    /// The notice has a new key in protocol 2 ("noticeCode"): a version 1 helper reading this file sees no
    /// notice (an object under its "notice" would make the whole file unreadable to it), and this one reads
    /// version 1's Polish text ("notice") only to translate it. The other keys and their types are version 1's.
    enum CodingKeys: String, CodingKey {
        case mode, owned, deadline, baseVersion, bootSessionUUID, cleanExit
        case notice = "noticeCode"
        case version1Notice = "notice"
    }

    /// The safety fields decode exactly as in version 1: a missing or mistyped one makes the file unreadable
    /// (start() then clears the flag). The notice never does.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let mode = try c.decode(HelperState.Mode.self, forKey: .mode)
        let owned = try c.decode(Bool.self, forKey: .owned)
        let deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        let baseVersion = try c.decode(Int.self, forKey: .baseVersion)
        let bootSessionUUID = try c.decode(String.self, forKey: .bootSessionUUID)
        let cleanExit = try c.decode(Bool.self, forKey: .cleanExit)
        var notice = try c.decodeIfPresent(HelperState.Notice.self, forKey: .notice)
        if notice == nil, let text = try? c.decodeIfPresent(String.self, forKey: .version1Notice) {
            notice = HelperState.Notice(version1: text)
        }
        self.init(mode: mode, owned: owned, deadline: deadline, baseVersion: baseVersion,
                  bootSessionUUID: bootSessionUUID, cleanExit: cleanExit, notice: notice)
    }

    /// Never writes "notice": the first save after an upgrade (start() always saves) leaves a protocol 2 file.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(owned, forKey: .owned)
        try c.encodeIfPresent(deadline, forKey: .deadline)
        try c.encode(baseVersion, forKey: .baseVersion)
        try c.encode(bootSessionUUID, forKey: .bootSessionUUID)
        try c.encode(cleanExit, forKey: .cleanExit)
        try c.encodeIfPresent(notice, forKey: .notice)
    }
}
