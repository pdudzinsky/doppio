import Foundation

/// Why the app has no working link to the helper. The menu words it (DoppioMenu's MenuText).
public enum LinkProblem: Equatable, Sendable {
    /// No connection: the daemon is not installed, not loaded, or went away.
    case notRunning
    /// Connected, but the hello got no answer in time.
    case notResponding
    /// The daemon speaks another protocol version.
    case otherVersion
    /// The daemon's answer could not be decoded.
    case unreadable
}

public enum HelperLink: Equatable, Sendable {
    case connecting
    case ready
    case unavailable(LinkProblem)
}

/// The helper as the app sees it: the root daemon over XPC, or an engine inside the app
/// (`--mock-helper`). Callbacks arrive on the client's callback queue.
public protocol HelperClient: AnyObject {
    var onState: ((HelperState) -> Void)? { get set }
    var onLink: ((HelperLink) -> Void)? { get set }
    func start()
    func stop()
    func setNoSleep(baseVersion: Int, duration: TimeInterval?, completion: @escaping (HelperReply?) -> Void)
    func setNormal(completion: @escaping (HelperReply?) -> Void)
    func restoreForeignFlag(completion: @escaping (HelperReply?) -> Void)
}

// MARK: - Daemon side

/// Serves `DoppioHelperXPC`. Everything runs on `queue`: the engine, the timers and the app lease.
public final class HelperXPCServer: NSObject, NSXPCListenerDelegate {
    public let queue: DispatchQueue
    public let engine: HelperEngine
    private let leaseSeconds: TimeInterval
    private let tickSeconds: TimeInterval
    private let allowPeer: (NSXPCConnection) -> Bool
    private var connections: [ObjectIdentifier: NSXPCConnection] = [:]
    /// Connections whose hello matched the protocol: only these keep the lease, get pushes and command.
    private var greeted: Set<ObjectIdentifier> = []
    private var tickTimer: DispatchSourceTimer?
    private var leaseTimer: DispatchSourceTimer?
    private var deadlineTimer: DispatchSourceTimer?
    private var armedDeadline: Date?
    private var pokeScheduled = false

    public init(engine: HelperEngine, queue: DispatchQueue, leaseSeconds: TimeInterval = 120,
                tickSeconds: TimeInterval = 30, allowPeer: @escaping (NSXPCConnection) -> Bool) {
        self.engine = engine
        self.queue = queue
        self.leaseSeconds = leaseSeconds
        self.tickSeconds = tickSeconds
        self.allowPeer = allowPeer
    }

    /// Call on `queue`, before the listener resumes: recovery runs before any app can connect.
    public func start() {
        dispatchPrecondition(condition: .onQueue(queue))
        engine.onChange = { [weak self] state in self?.stateChanged(state) }
        engine.start()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + tickSeconds, repeating: tickSeconds, leeway: .seconds(2))
        timer.setEventHandler { [weak self] in self?.engine.tick() }
        timer.resume()
        tickTimer = timer
        updateLease()
    }

    /// Power, thermal or pmset notification: re-read everything soon (bursts coalesce).
    public func poke() {
        queue.async {
            guard !self.pokeScheduled else { return }
            self.pokeScheduled = true
            self.queue.asyncAfter(deadline: .now() + 0.5) {
                self.pokeScheduled = false
                self.engine.tick()
            }
        }
    }

    /// SIGTERM. Call on `queue`.
    public func terminate() {
        dispatchPrecondition(condition: .onQueue(queue))
        engine.terminate()
    }

    public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard allowPeer(connection) else { return false }
        let id = ObjectIdentifier(connection)
        connection.exportedInterface = NSXPCInterface(with: DoppioHelperXPC.self)
        connection.exportedObject = HelperService(server: self, connection: id)
        connection.remoteObjectInterface = NSXPCInterface(with: DoppioAppXPC.self)
        connection.invalidationHandler = { [weak self] in self?.queue.async { self?.drop(id) } }
        connection.interruptionHandler = { [weak self] in self?.queue.async { self?.drop(id) } }
        queue.sync {
            connections[id] = connection
            updateLease()
        }
        connection.resume()
        return true
    }

    private func drop(_ id: ObjectIdentifier) {
        connections[id] = nil
        greeted.remove(id)
        updateLease()
    }

    /// Call on `queue`: the connection's hello matched the protocol.
    fileprivate func greet(_ id: ObjectIdentifier) {
        guard connections[id] != nil else { return }
        greeted.insert(id)
        updateLease()
    }

    /// Call on `queue`.
    fileprivate func isGreeted(_ id: ObjectIdentifier) -> Bool { greeted.contains(id) }

    private func stateChanged(_ state: HelperState) {
        let data = Wire.data(state)
        for (id, connection) in connections where greeted.contains(id) {
            (connection.remoteObjectProxyWithErrorHandler { _ in } as? DoppioAppXPC)?.stateDidChange(data)
        }
        armDeadline(state)
        updateLease()
    }

    /// Stay Awake lasts while the app is connected; it gets `leaseSeconds` to come back.
    /// A connection counts only after a matching hello: an app of another version, which cannot
    /// switch the mode off, must not keep it on.
    private func updateLease() {
        guard engine.persisted.mode == .noSleep, greeted.isEmpty else {
            leaseTimer?.cancel()
            leaseTimer = nil
            return
        }
        guard leaseTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + leaseSeconds)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.leaseTimer?.cancel()
            self.leaseTimer = nil
            if self.greeted.isEmpty { self.engine.leaseExpired() }
        }
        timer.resume()
        leaseTimer = timer
    }

    /// The limit is a wall-clock time: a strict wall timer, so the end the menu shows and the daemon agree.
    private func armDeadline(_ state: HelperState) {
        let target = state.mode == .noSleep ? state.deadline : nil
        guard target != armedDeadline else { return }
        deadlineTimer?.cancel()
        deadlineTimer = nil
        armedDeadline = target
        guard let target else { return }
        let seconds = target.timeIntervalSince1970 + 0.05
        let wall = DispatchWallTime(timespec: timespec(tv_sec: Int(seconds),
                                                       tv_nsec: Int((seconds - seconds.rounded(.down)) * 1e9)))
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.schedule(wallDeadline: wall)
        timer.setEventHandler { [weak self] in self?.engine.tick() }
        timer.resume()
        deadlineTimer = timer
    }
}

/// One per connection; every call hops onto the server's queue.
final class HelperService: NSObject, DoppioHelperXPC {
    private weak var server: HelperXPCServer?
    private let connection: ObjectIdentifier

    init(server: HelperXPCServer, connection: ObjectIdentifier) {
        self.server = server
        self.connection = connection
    }

    func hello(_ protocolVersion: Int, reply: @escaping (Data) -> Void) {
        guard let server else { return reply(Data()) }
        let id = connection
        server.queue.async {
            let matches = protocolVersion == DoppioIDs.protocolVersion
            if matches { server.greet(id) }
            reply(Wire.data(HelperReply(outcome: matches ? .ok : .protocolMismatch, state: server.engine.state)))
        }
    }

    func setNoSleep(baseVersion: Int, durationSeconds: Double, reply: @escaping (Data) -> Void) {
        command(reply) { $0.setNoSleep(baseVersion: baseVersion, duration: durationSeconds > 0 ? durationSeconds : nil) }
    }

    func setNormal(_ reply: @escaping (Data) -> Void) {
        command(reply) { $0.setNormal() }
    }

    func restoreForeignFlag(_ reply: @escaping (Data) -> Void) {
        command(reply) { $0.restoreForeignFlag() }
    }

    /// Commands need a matching hello on this connection first.
    private func command(_ reply: @escaping (Data) -> Void, _ body: @escaping (HelperEngine) -> HelperReply) {
        guard let server else { return reply(Data()) }
        let id = connection
        server.queue.async {
            guard server.isGreeted(id) else {
                return reply(Wire.data(HelperReply(outcome: .protocolMismatch, state: server.engine.state)))
            }
            reply(Wire.data(body(server.engine)))
        }
    }
}

// MARK: - App side

/// Connects to doppiod, says hello, receives state pushes and reconnects when the daemon goes away.
public final class XPCHelperClient: NSObject, HelperClient, DoppioAppXPC {
    public var onState: ((HelperState) -> Void)?
    public var onLink: ((HelperLink) -> Void)?

    private let makeConnection: () -> NSXPCConnection
    private let callbackQueue: DispatchQueue
    private let helloTimeout: TimeInterval
    private let work = DispatchQueue(label: "com.doppio.app.xpc")
    // On `work`:
    private var connection: NSXPCConnection?
    private var established = false   // the current connection's hello matched
    private var helloCount = 0
    private var stopped = false
    private var retryDelay: TimeInterval = 1

    public init(callbackQueue: DispatchQueue = .main, helloTimeout: TimeInterval = 5,
                makeConnection: @escaping () -> NSXPCConnection) {
        self.callbackQueue = callbackQueue
        self.helloTimeout = helloTimeout
        self.makeConnection = makeConnection
    }

    /// The installed daemon (a LaunchDaemon, so the lookup is privileged).
    public static func system() -> XPCHelperClient {
        XPCHelperClient { NSXPCConnection(machServiceName: DoppioIDs.helperMachService, options: .privileged) }
    }

    public func start() {
        work.async { self.connect() }
    }

    public func stop() {
        work.async {
            self.stopped = true
            self.established = false
            self.connection?.invalidate()
            self.connection = nil
        }
    }

    public func setNoSleep(baseVersion: Int, duration: TimeInterval?, completion: @escaping (HelperReply?) -> Void) {
        call(completion) { $0.setNoSleep(baseVersion: baseVersion, durationSeconds: duration ?? 0, reply: $1) }
    }

    public func setNormal(completion: @escaping (HelperReply?) -> Void) {
        call(completion) { $0.setNormal($1) }
    }

    public func restoreForeignFlag(completion: @escaping (HelperReply?) -> Void) {
        call(completion) { $0.restoreForeignFlag($1) }
    }

    // DoppioAppXPC: the daemon pushes every change; it counts only after a matching hello.
    public func stateDidChange(_ state: Data) {
        guard let decoded = Wire.decode(HelperState.self, from: state) else { return }
        work.async { if self.established { self.deliver(decoded) } }
    }

    private func connect() {
        guard !stopped, connection == nil else { return }
        let c = makeConnection()
        c.remoteObjectInterface = NSXPCInterface(with: DoppioHelperXPC.self)
        c.exportedInterface = NSXPCInterface(with: DoppioAppXPC.self)
        c.exportedObject = self
        c.invalidationHandler = { [weak self, weak c] in self?.work.async { self?.lost(c, invalidated: true) } }
        c.interruptionHandler = { [weak self, weak c] in self?.work.async { self?.lost(c, invalidated: false) } }
        connection = c
        established = false
        c.resume()
        hello(c)
    }

    private func hello(_ c: NSXPCConnection) {
        helloCount += 1
        let attempt = helloCount
        let proxy = c.remoteObjectProxyWithErrorHandler { _ in } as? DoppioHelperXPC
        proxy?.hello(DoppioIDs.protocolVersion) { [weak self] data in
            self?.work.async { self?.answered(data, on: c) }
        }
        // A daemon that never answers would leave the menu "connecting" for good.
        work.asyncAfter(deadline: .now() + helloTimeout) { [weak self] in
            guard let self, attempt == self.helloCount, c === self.connection,
                  !self.established, !self.stopped else { return }
            self.report(.unavailable(.notResponding))
        }
    }

    private func answered(_ data: Data, on c: NSXPCConnection) {
        guard c === connection, !stopped else { return }
        let reply = Wire.decode(HelperReply.self, from: data)
        guard let reply, reply.outcome != .protocolMismatch else {
            // An app of another version lets go: while its connection is open, the daemon's lease
            // would never run. It does not reconnect; a reinstall restarts it.
            connection = nil
            established = false
            c.invalidate()
            return report(.unavailable(reply == nil ? .unreadable : .otherVersion))
        }
        established = true
        retryDelay = 1
        report(.ready)
        deliver(reply.state)
    }

    private func lost(_ c: NSXPCConnection?, invalidated: Bool) {
        guard let c, c === connection else { return }
        if invalidated { connection = nil }
        established = false
        guard !stopped else { return }
        report(.unavailable(.notRunning))
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 10)
        work.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.stopped else { return }
            if let current = self.connection { self.hello(current) } else { self.connect() }
        }
    }

    private func call(_ completion: @escaping (HelperReply?) -> Void,
                      _ body: @escaping (DoppioHelperXPC, @escaping (Data) -> Void) -> Void) {
        work.async {
            guard self.established, let c = self.connection,
                  let proxy = c.remoteObjectProxyWithErrorHandler({ _ in
                      self.callbackQueue.async { completion(nil) }
                  }) as? DoppioHelperXPC else {
                self.callbackQueue.async { completion(nil) }
                return
            }
            body(proxy) { data in
                let reply = Wire.decode(HelperReply.self, from: data)
                if let reply { self.deliver(reply.state) }
                self.callbackQueue.async { completion(reply) }
            }
        }
    }

    private func deliver(_ state: HelperState) {
        callbackQueue.async { self.onState?(state) }
    }

    private func report(_ link: HelperLink) {
        callbackQueue.async { self.onLink?(link) }
    }
}

/// `--mock-helper`: the daemon's engine inside the app, with the flag in memory.
/// Nothing touches the Mac's power settings.
public final class InProcessHelperClient: HelperClient {
    public var onState: ((HelperState) -> Void)?
    public var onLink: ((HelperLink) -> Void)?
    public let engine: HelperEngine
    private let queue = DispatchQueue(label: "com.doppio.mock-helper")
    private let callbackQueue: DispatchQueue
    private var timer: DispatchSourceTimer?

    public init(engine: HelperEngine, callbackQueue: DispatchQueue = .main) {
        self.engine = engine
        self.callbackQueue = callbackQueue
    }

    /// A MacBook on battery at 80 %.
    public static func demo() -> InProcessHelperClient {
        let engine = HelperEngine(flag: MemoryFlag(), power: FixedPower(), sleeper: RecordingSleeper(),
                                  store: MemoryStore(), bootSessionUUID: "mock")
        engine.pause = { _ in }
        return InProcessHelperClient(engine: engine)
    }

    public func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.engine.onChange = { [weak self] state in
                guard let self else { return }
                self.callbackQueue.async { self.onState?(state) }
            }
            self.callbackQueue.async { self.onLink?(.ready) }
            self.engine.start()
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in self?.engine.tick() }
            timer.resume()
            self.timer = timer
        }
    }

    public func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
        }
    }

    public func setNoSleep(baseVersion: Int, duration: TimeInterval?, completion: @escaping (HelperReply?) -> Void) {
        run(completion) { $0.setNoSleep(baseVersion: baseVersion, duration: duration) }
    }

    public func setNormal(completion: @escaping (HelperReply?) -> Void) {
        run(completion) { $0.setNormal() }
    }

    public func restoreForeignFlag(completion: @escaping (HelperReply?) -> Void) {
        run(completion) { $0.restoreForeignFlag() }
    }

    private func run(_ completion: @escaping (HelperReply?) -> Void, _ body: @escaping (HelperEngine) -> HelperReply) {
        queue.async {
            let reply = body(self.engine)
            self.callbackQueue.async { completion(reply) }
        }
    }
}
