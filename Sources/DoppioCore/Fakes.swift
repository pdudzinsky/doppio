import Foundation

// In-memory stand-ins for the daemon's system access: the tests and `Doppio --mock-helper`.

public final class MemoryFlag: FlagControl {
    public var value: Bool
    public var writable = true
    public var readable = true
    public private(set) var writes: [Bool] = []
    public var onWrite: ((Bool) -> Void)?

    public init(_ value: Bool = false) { self.value = value }

    public func readSleepDisabled() -> Bool? { readable ? value : nil }

    public func writeSleepDisabled(_ on: Bool) -> Bool {
        writes.append(on)
        onWrite?(on)
        guard writable else { return false }
        value = on
        return true
    }
}

public final class FixedPower: PowerReading {
    public var current: PowerSnapshot

    public init(_ snapshot: PowerSnapshot = PowerSnapshot(onBattery: true, batteryPercent: 80, batteryTemperatureC: 30)) {
        current = snapshot
    }

    public func snapshot() -> PowerSnapshot { current }
}

public final class RecordingSleeper: SystemSleeping {
    public private(set) var calls = 0
    public var accepts = true

    public init() {}

    public func sleepNow() -> Bool {
        calls += 1
        return accepts
    }
}

public final class MemoryStore: StateStoring {
    public var stored: StoreLoad
    public var failSaves = false
    public private(set) var saves: [PersistedState] = []

    public init(_ initial: StoreLoad = .missing) { stored = initial }

    public func load() -> StoreLoad { stored }

    public func save(_ state: PersistedState) throws {
        if failSaves { throw CocoaError(.fileWriteNoPermission) }
        saves.append(state)
        stored = .loaded(state)
    }
}
