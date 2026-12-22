// doppiod: the root LaunchDaemon. It owns SleepDisabled, the guards, the limit and the recovery;
// the app only asks it over XPC. Installed by scripts/install.sh, stopped with SIGTERM.

import DoppioCore
import Foundation
import IOKit.pwr_mgt
import notify
import os

let logger = Logger(subsystem: DoppioIDs.logSubsystem, category: "daemon")

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("doppiod runs as root under launchd: make install (README).\n".utf8))
    exit(64)
}

/// Explicit sleep for the lid-closed rule. macOS may refuse for a moment right after the flag clears.
final class IOPMSleeper: SystemSleeping {
    func sleepNow() -> Bool {
        let port = IOPMFindPowerManagement(kIOMainPortDefault)
        guard port != 0 else { return false }
        defer { IOServiceClose(port) }
        let notPermitted = IOReturn(bitPattern: 0xE000_02E2)
        let giveUp = DispatchTime.now() + 5
        var attempts = 0
        while true {
            attempts += 1
            let result = IOPMSleepSystem(port)
            if result == 0 {
                logger.notice("IOPMSleepSystem ok after \(attempts, privacy: .public) attempt(s)")
                return true
            }
            guard result == notPermitted, DispatchTime.now() < giveUp else {
                logger.error("IOPMSleepSystem 0x\(String(UInt32(bitPattern: result), radix: 16), privacy: .public) after \(attempts, privacy: .public) attempt(s)")
                return false
            }
            usleep(250_000)
        }
    }
}

/// The engine queue must answer within 60 s; otherwise abort, and launchd's restart runs the crash recovery.
final class Heartbeat: @unchecked Sendable {
    private let lock = NSLock()
    private var last = DispatchTime.now()

    func beat() { lock.withLock { last = .now() } }
    var age: Double { lock.withLock { Double(DispatchTime.now().uptimeNanoseconds - last.uptimeNanoseconds) / 1e9 } }
}

let queue = DispatchQueue(label: "com.doppio.helper.engine")
let directory = DoppioIDs.supportDirectory
let directoryProblem = SupportDirectory.problem(at: directory)
let store: StateStoring = directoryProblem == nil ? FileStateStore(directory: directory) : UnavailableStore()
let engine = HelperEngine(flag: PmsetFlag(), power: SystemPowerReader(), sleeper: IOPMSleeper(),
                          store: store, bootSessionUUID: BootSession.identifier())
engine.log = { logger.notice("\($0, privacy: .public)") }
if let directoryProblem { engine.failClosed("\(directory): \(directoryProblem)") }

let ownerUID = HelperConfig.load(directory: directory)?.ownerUID
if ownerUID == nil { logger.error("config.json missing or unsafe: no app may connect") }

let server = HelperXPCServer(engine: engine, queue: queue) { connection in
    guard let ownerUID, connection.effectiveUserIdentifier == ownerUID else {
        logger.error("connection refused: uid \(connection.effectiveUserIdentifier, privacy: .public)")
        return false
    }
    return true
}
queue.sync { server.start() }

signal(SIGTERM, SIG_IGN)
let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
sigterm.setEventHandler {
    logger.notice("SIGTERM: back to normal")
    server.terminate()
    exit(0)
}
sigterm.resume()

var notifyTokens: [Int32] = []
for name in ["com.apple.system.powersources.source", "com.apple.system.powersources.percent",
             "com.apple.system.thermalpressurelevel", "com.apple.system.powermanagement.prefschange"] {
    var token: Int32 = 0
    if notify_register_dispatch(name, &token, queue, { _ in server.poke() }) == NOTIFY_STATUS_OK {
        notifyTokens.append(token)
    }
}

let heartbeat = Heartbeat()
let watchdog = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.doppio.helper.watchdog"))
watchdog.schedule(deadline: .now() + 10, repeating: 10)
watchdog.setEventHandler {
    if heartbeat.age > 60 {
        logger.fault("engine queue stuck for 60 s: abort")
        abort()
    }
    queue.async { heartbeat.beat() }
}
watchdog.resume()

let listener = NSXPCListener(machServiceName: DoppioIDs.helperMachService)
listener.delegate = server
listener.resume()
logger.notice("doppiod ready, boot \(BootSession.identifier(), privacy: .public)")
dispatchMain()
