import Foundation
import Testing
@testable import DoppioCore

@Suite struct GuardTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func smartBatteryTemperature() throws {
        let celsius = try #require(Guards.celsius(fromSmartBattery: 3046))
        #expect(abs(celsius - 31.45) < 0.001)
        #expect(Guards.celsius(fromSmartBattery: 2000) == nil)
        #expect(Guards.celsius(fromSmartBattery: 3600) == nil)
    }

    @Test(arguments: [
        (PowerSnapshot(onBattery: true, batteryPercent: 19), GuardTrip.batteryLow(percent: 19, limitPercent: 20)),
        (PowerSnapshot(onBattery: true, batteryPercent: 50, timeToEmptyMinutes: 20), .batteryTimeLow(limitMinutes: 30)),
        (PowerSnapshot(onBattery: false, batteryWarning: true), .batteryCritical),
        (PowerSnapshot(batteryTemperatureC: 45), .batteryHot(limitCelsius: 45)),
        (PowerSnapshot(thermalLevel: 3), .overheated),
    ])
    func trips(_ example: (PowerSnapshot, GuardTrip)) {
        #expect(Guards.tripReason(example.0, heavySince: nil, now: now) == example.1)
    }

    /// The first matching guard wins, in the order of Guards.tripReason.
    @Test func theOrderOfTheGuards() {
        let everything = PowerSnapshot(onBattery: true, batteryPercent: 10, timeToEmptyMinutes: 5, batteryWarning: true,
                                       batteryTemperatureC: 50, thermalLevel: 3)
        #expect(Guards.tripReason(everything, heavySince: nil, now: now) == .overheated)
        var p = everything
        p.thermalLevel = 0
        #expect(Guards.tripReason(p, heavySince: nil, now: now) == .batteryHot(limitCelsius: 45))
        p.batteryTemperatureC = 30
        #expect(Guards.tripReason(p, heavySince: nil, now: now) == .batteryCritical)
        p.batteryWarning = false
        #expect(Guards.tripReason(p, heavySince: nil, now: now) == .batteryLow(percent: 10, limitPercent: 20))
        p.batteryPercent = 40
        #expect(Guards.tripReason(p, heavySince: nil, now: now) == .batteryTimeLow(limitMinutes: 30))
    }

    @Test func onPowerAdapterTheBatteryLevelDoesNotMatter() {
        #expect(Guards.tripReason(PowerSnapshot(onBattery: false, batteryPercent: 5), heavySince: nil, now: now) == nil)
    }

    @Test func heavyThermalNeedsTheLidClosedAnd60Seconds() {
        let heavy = PowerSnapshot(thermalLevel: 2, lidClosed: true)
        #expect(Guards.tripReason(heavy, heavySince: now.addingTimeInterval(-30), now: now) == nil)
        #expect(Guards.tripReason(heavy, heavySince: now.addingTimeInterval(-60), now: now) == .overheated)
        let lidOpen = PowerSnapshot(thermalLevel: 2)
        #expect(Guards.tripReason(lidOpen, heavySince: now.addingTimeInterval(-600), now: now) == nil)
    }

    @Test func enablingNeeds25Percent() {
        #expect(Guards.enableBlocker(PowerSnapshot(onBattery: true, batteryPercent: 24), now: now)
                == .batteryBelowEnable(percent: 24, requiredPercent: 25))
        #expect(Guards.enableBlocker(PowerSnapshot(onBattery: true, batteryPercent: 25), now: now) == nil)
        // The level check comes first: below 20 % it is still the 25 % rule, not the guard's.
        #expect(Guards.enableBlocker(PowerSnapshot(onBattery: true, batteryPercent: 19), now: now)
                == .batteryBelowEnable(percent: 19, requiredPercent: 25))
    }

    @Test func aGuardThatWouldTripBlocksEnabling() {
        #expect(Guards.enableBlocker(PowerSnapshot(thermalLevel: 3), now: now) == .guardTrip(.overheated))
        #expect(Guards.enableBlocker(PowerSnapshot(onBattery: true, batteryPercent: 50, timeToEmptyMinutes: 20), now: now)
                == .guardTrip(.batteryTimeLow(limitMinutes: 30)))
        // Heavy pressure with the lid closed needs a minute of it, which enabling has not seen.
        #expect(Guards.enableBlocker(PowerSnapshot(thermalLevel: 2, lidClosed: true), now: now) == nil)
    }
}

@Suite struct FormatTests {
    /// Warsaw's time zone, with the formatting locale as the calendar's locale (as in the app).
    func formats(_ locale: String) -> Formats {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        calendar.locale = Locale(identifier: locale)
        return Formats(locale: Locale(identifier: locale), calendar: calendar)
    }

    /// 14 December 2026 is a Monday.
    func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        formats("pl_PL").calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    /// Foundation puts no-break spaces between a number and its unit, and before AM/PM.
    func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
    }

    @Test func countdownRoundsUpToTheMinute() {
        let pl = Locale(identifier: "pl_PL")
        #expect(plain(Formats.countdown(3 * 3600 + 41 * 60 + 30, locale: pl)) == "3 godz. 42 min")
        #expect(plain(Formats.countdown(7200, locale: pl)) == "2 godz.")
        #expect(plain(Formats.countdown(30, locale: pl)) == "1 min")
        let en = Locale(identifier: "en")
        #expect(plain(Formats.countdown(3 * 3600 + 41 * 60 + 30, locale: en)) == "3 hr 42 min")
        #expect(plain(Formats.countdown(7200, locale: en)) == "2 hr")
        #expect(plain(Formats.countdown(30, locale: en)) == "1 min")
    }

    @Test func spokenCountdown() {
        let pl = Locale(identifier: "pl_PL")
        #expect(plain(Formats.spokenCountdown(3 * 3600 + 42 * 60, locale: pl)) == "3 godziny i 42 minuty")
        #expect(plain(Formats.spokenCountdown(5 * 3600, locale: pl)) == "5 godzin")
        let en = Locale(identifier: "en")
        #expect(plain(Formats.spokenCountdown(3 * 3600 + 42 * 60, locale: en)) == "3 hours, 42 minutes")
        #expect(plain(Formats.spokenCountdown(3600 + 60, locale: en)) == "1 hour, 1 minute")
    }

    /// Template "jmm": the region's 12- or 24-hour clock, AM/PM after U+202F.
    @Test(arguments: [("en_US", "6:50\u{202F}PM", "9:05\u{202F}AM"), ("en_GB", "18:50", "09:05"),
                      ("en_PL", "18:50", "09:05"), ("pl_PL", "18:50", "09:05")])
    func clockTime(_ example: (String, String, String)) {
        let formats = formats(example.0)
        #expect(formats.time(date(14, 18, 50)) == example.1)
        #expect(formats.time(date(17, 9, 5)) == example.2)
    }

    @Test(arguments: [("en_US", "Mon, Dec 21"), ("en_GB", "Mon 21 Dec"), ("en_PL", "Mon, 21 Dec")])
    func dateTemplate(_ example: (String, String)) {
        #expect(formats(example.0).template("EEEMMMd", date(21, 12, 0)) == example.1)
    }

    /// Polish keeps its fixed patterns.
    @Test func datePattern() {
        #expect(formats("pl_PL").pattern("EEE d MMM", date(17, 9, 5)) == "czw. 17 gru")
        #expect(formats("pl_PL").pattern("d MMMM", date(17, 9, 5)) == "17 grudnia")
    }

    @Test func tomorrow() {
        let formats = formats("pl_PL")
        #expect(formats.isTomorrow(date(15, 0, 5), date(14, 23, 50)))
        #expect(!formats.isTomorrow(date(14, 23, 59), date(14, 23, 50)))
        #expect(!formats.isTomorrow(date(16, 0, 5), date(14, 23, 50)))
    }

    @Test func pmsetOutput() {
        let sample = "System-wide power settings:\n SleepDisabled\t\t1\nCurrently in use:\n standby              1\n"
        #expect(Pmset.sleepDisabled(fromPmsetG: sample) == true)
        #expect(Pmset.sleepDisabled(fromPmsetG: " SleepDisabled\t\t0\n") == false)
        #expect(Pmset.sleepDisabled(fromPmsetG: " standby 1\n") == nil)
        #expect(Pmset.sleepDisabled(fromPmsetG: " SleepDisabled\t\tyes\n") == nil)
    }

    /// A Mac where nobody ever ran `pmset disablesleep` has no SleepDisabled line at all.
    @Test func missingSleepDisabledLineMeansOff() {
        #expect(Pmset.sleepDisabled(fromPmsetG: "Currently in use:\n standby              1\n") == false)
        #expect(Pmset.sleepDisabled(fromPmsetG: "System-wide power settings:\nCurrently in use:\n standby 1\n") == false)
        #expect(Pmset.sleepDisabled(fromPmsetG: "") == nil)
    }
}

@Suite struct SystemFileTests {
    func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("doppio-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url.path
    }

    @Test func stateFileRoundTrip() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let store = FileStateStore(directory: directory)
        #expect(store.load() == .missing)
        let state = PersistedState(mode: .noSleep, owned: true, deadline: Date(timeIntervalSince1970: 1_800_000_000),
                                   baseVersion: 7, bootSessionUUID: "b", cleanExit: false,
                                   notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20)))
        try store.save(state)
        #expect(store.load() == .loaded(state))
        let attributes = try FileManager.default.attributesOfItem(atPath: directory + "/state.json")
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(!FileManager.default.fileExists(atPath: directory + "/.state.json.tmp"))
        try Data("{".utf8).write(to: URL(fileURLWithPath: directory + "/state.json"))
        #expect(store.load() == .unreadable)
    }

    @Test func stateFileThatIsASymlinkIsUnreadable() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        symlink("/etc/hosts", directory + "/state.json")
        #expect(FileStateStore(directory: directory).load() == .unreadable)
    }

    @Test func supportDirectoryChecks() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        #expect(SupportDirectory.problem(at: directory, requireRoot: false) == nil)
        #expect(SupportDirectory.problem(at: directory) == "not owned by root")
        chmod(directory, 0o777)
        #expect(SupportDirectory.problem(at: directory, requireRoot: false) == "writable by group or others")
        let link = directory + "-link"
        symlink(directory, link)
        defer { unlink(link) }
        #expect(SupportDirectory.problem(at: link, requireRoot: false) == "not a directory")
        let missing = directory + "/new"
        #expect(SupportDirectory.problem(at: missing, requireRoot: false) == nil)
        #expect(FileManager.default.fileExists(atPath: missing))
    }

    @Test func configMustBeASafeFile() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/config.json"
        try Data(#"{"ownerUID":501}"#.utf8).write(to: URL(fileURLWithPath: path))
        chmod(path, 0o644)
        #expect(HelperConfig.load(directory: directory, requireRoot: false) == HelperConfig(ownerUID: 501))
        #expect(HelperConfig.load(directory: directory) == nil)
        chmod(path, 0o666)
        #expect(HelperConfig.load(directory: directory, requireRoot: false) == nil)
    }

    /// Reads only (`pmset -g`): nothing in the tests writes power settings.
    @Test func pmsetCanBeRead() {
        #expect(PmsetFlag().readSleepDisabled() != nil)
    }

    @Test func bootSessionIsStable() {
        #expect(BootSession.identifier() == BootSession.identifier())
        #expect(BootSession.identifier() != "unknown")
    }

    @Test func persistedStateSurvivesJSON() throws {
        for (notice, _) in CodeSamples.notices {
            let state = PersistedState(mode: .noSleep, owned: true, deadline: Date(timeIntervalSince1970: 1_800_000_123),
                                       baseVersion: 3, bootSessionUUID: "x", cleanExit: true, notice: notice)
            #expect(Wire.decode(PersistedState.self, from: try Wire.encode(state)) == state)
        }
    }

    // MARK: Protocol 1's state.json

    func stateFile(_ json: String) throws -> (store: FileStateStore, directory: String) {
        let directory = try temporaryDirectory()
        try Data(json.utf8).write(to: URL(fileURLWithPath: directory + "/state.json"))
        return (FileStateStore(directory: directory), directory)
    }

    /// An upgrade never takes the unreadable path: every file version 1 wrote loads, with its six safety fields
    /// as version 1 read them and its notice as a code.
    @Test(arguments: Version1.stateFiles)
    func version1StateFilesLoad(_ file: Version1.StateFile) throws {
        let (store, directory) = try stateFile(file.json)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let v1 = try #require(Wire.decode(V1PersistedState.self, from: bytes(file.json)))
        guard case .loaded(let state) = store.load() else {
            Issue.record("not loaded: \(file.json)")
            return
        }
        #expect(state.hasSafetyFields(of: v1))
        #expect(state.notice == file.notice)
    }

    @Test(arguments: Version1.unreadableFiles)
    func filesVersion1CouldNotReadAreStillUnreadable(_ json: String) throws {
        let (store, directory) = try stateFile(json)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        #expect(store.load() == .unreadable)
    }

    /// install.sh greps state.json for "owned":true and uninstall.sh for "owned":false; the notice is under
    /// "noticeCode", never under version 1's "notice".
    @Test func theWrittenFileKeepsWhatTheScriptsReadAndNoNoticeKey() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let store = FileStateStore(directory: directory)
        for owned in [true, false] {
            try store.save(PersistedState(mode: .normal, owned: owned, baseVersion: 8, bootSessionUUID: "b",
                                          notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20))))
            let file = try String(contentsOfFile: directory + "/state.json", encoding: .utf8)
            #expect(file == #"{"baseVersion":8,"bootSessionUUID":"b","cleanExit":false,"mode":"normal","#
                + #""noticeCode":{"code":"batteryLow","limitPercent":20,"percent":19},"owned":\#(owned)}"#)
            #expect(file.contains(owned ? #""owned":true"# : #""owned":false"#))
            #expect(!file.contains(#""notice":"#))
        }
        try store.save(PersistedState(mode: .noSleep, owned: true, bootSessionUUID: "b"))
        let quiet = try String(contentsOfFile: directory + "/state.json", encoding: .utf8)
        #expect(quiet == #"{"baseVersion":1,"bootSessionUUID":"b","cleanExit":false,"mode":"noSleep","owned":true}"#)
    }

    /// A downgrade neither: a version 1 helper reads this file, without its notice (a key it does not know).
    @Test func aVersion1HelperReadsTheFile() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        for (notice, _) in CodeSamples.notices {
            let state = PersistedState(mode: .normal, owned: false, deadline: Date(timeIntervalSince1970: 1_800_000_000),
                                       baseVersion: 8, bootSessionUUID: "b", cleanExit: true, notice: notice)
            try FileStateStore(directory: directory).save(state)
            let data = try Data(contentsOf: URL(fileURLWithPath: directory + "/state.json"))
            let v1 = try #require(Wire.decode(V1PersistedState.self, from: data))
            #expect(state.hasSafetyFields(of: v1))
            #expect(v1.notice == nil)
        }
    }
}
