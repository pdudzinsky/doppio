import Darwin
import Foundation

/// state.json: written to a temporary file, flushed to disk, then renamed into place.
public final class FileStateStore: StateStoring {
    public let directory: String

    public init(directory: String) { self.directory = directory }

    private var path: String { directory + "/state.json" }

    public func load() -> StoreLoad {
        var info = stat()
        guard lstat(path, &info) == 0 else { return errno == ENOENT ? .missing : .unreadable }
        guard info.st_mode & S_IFMT == S_IFREG,
              let data = FileManager.default.contents(atPath: path),
              let state = Wire.decode(PersistedState.self, from: data) else { return .unreadable }
        return .loaded(state)
    }

    public func save(_ state: PersistedState) throws {
        let data = try Wire.encode(state)
        let temporary = directory + "/.state.json.tmp"
        unlink(temporary)
        let fd = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw POSIXError.current }
        let written = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        let flushed = written == data.count && (fcntl(fd, F_FULLFSYNC) == 0 || fsync(fd) == 0)
        close(fd)
        guard flushed, rename(temporary, path) == 0 else {
            let error = POSIXError.current
            unlink(temporary)
            throw error
        }
        let directoryFD = open(directory, O_RDONLY | O_CLOEXEC)
        if directoryFD >= 0 {
            _ = fsync(directoryFD)
            close(directoryFD)
        }
    }
}

/// Used when the state directory cannot be trusted: nothing is read, nothing is written,
/// so Stay Awake stays unavailable.
public final class UnavailableStore: StateStoring {
    public init() {}
    public func load() -> StoreLoad { .unreadable }
    public func save(_ state: PersistedState) throws { throw POSIXError(.EACCES) }
}

public enum SupportDirectory {
    /// Creates the directory when it is missing. Nil when the daemon may keep its state there,
    /// otherwise why not.
    public static func problem(at path: String, requireRoot: Bool = true) -> String? {
        var info = stat()
        if lstat(path, &info) != 0 {
            guard errno == ENOENT, mkdir(path, 0o755) == 0, lstat(path, &info) == 0 else {
                return "cannot create it (errno \(errno))"
            }
        }
        if info.st_mode & S_IFMT != S_IFDIR { return "not a directory" }
        if requireRoot && info.st_uid != 0 { return "not owned by root" }
        if info.st_mode & 0o022 != 0 { return "writable by group or others" }
        return nil
    }
}

/// config.json, written by the installer: which user's app may connect.
public struct HelperConfig: Codable, Equatable, Sendable {
    public var ownerUID: UInt32

    public init(ownerUID: UInt32) { self.ownerUID = ownerUID }

    public static func load(directory: String, requireRoot: Bool = true) -> HelperConfig? {
        let path = directory + "/config.json"
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              !requireRoot || info.st_uid == 0, info.st_mode & 0o022 == 0,
              let data = FileManager.default.contents(atPath: path) else { return nil }
        return Wire.decode(HelperConfig.self, from: data)
    }
}

/// SleepDisabled through pmset. Writing needs root.
public final class PmsetFlag: FlagControl {
    public init() {}

    public func readSleepDisabled() -> Bool? {
        guard let result = Shell.run("/usr/bin/pmset", ["-g"]), result.status == 0 else { return nil }
        return Pmset.sleepDisabled(fromPmsetG: result.output)
    }

    public func writeSleepDisabled(_ on: Bool) -> Bool {
        Shell.run("/usr/bin/pmset", ["-a", "disablesleep", on ? "1" : "0"])?.status == 0
    }
}

enum Shell {
    private final class Box: @unchecked Sendable { var data = Data() }

    /// Nil when the program cannot start or runs longer than `timeout`.
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 5) -> (status: Int32, output: String)? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "C"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let box = Box()
        let reader = DispatchGroup()
        reader.enter()
        DispatchQueue.global(qos: .utility).async {
            box.data = pipe.fileHandleForReading.readDataToEndOfFile()
            reader.leave()
        }
        if reader.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: box.data, as: UTF8.self))
    }
}

public enum BootSession {
    /// Changes with every boot; SleepDisabled survives a restart, Stay Awake does not.
    public static func identifier() -> String {
        if let uuid = sysctlString("kern.bootsessionuuid"), !uuid.isEmpty { return uuid }
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 { return "boottime-\(boot.tv_sec)" }
        return "unknown"
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }
}

extension POSIXError {
    static var current: POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}
