import Foundation
import Testing
@testable import DoppioCore

final class StateLog: @unchecked Sendable {
    private let lock = NSLock()
    private var states: [HelperState] = []
    private var links: [HelperLink] = []

    func append(_ state: HelperState) { lock.withLock { states.append(state) } }
    func append(_ link: HelperLink) { lock.withLock { links.append(link) } }
    var last: HelperState? { lock.withLock { states.last } }
    var lastLink: HelperLink? { lock.withLock { links.last } }
}

struct Timeout: Error {}

func eventually<T>(_ seconds: TimeInterval = 5, _ probe: () -> T?) async throws -> T {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if let value = probe() { return value }
        try await Task.sleep(for: .milliseconds(20))
    }
    throw Timeout()
}

/// The real XPC path (interfaces, JSON replies, pushes, the lease) over an anonymous listener:
/// no launchd, no root, the flag in memory.
@Suite(.serialized) struct XPCTests {
    @Test func appAndDaemonTalkAndTheLeaseEndsTheMode() async throws {
        let flag = MemoryFlag()
        let engine = HelperEngine(flag: flag, power: FixedPower(), sleeper: RecordingSleeper(),
                                  store: MemoryStore(), bootSessionUUID: "b")
        engine.pause = { _ in }
        let queue = DispatchQueue(label: "test.engine")
        let server = HelperXPCServer(engine: engine, queue: queue, leaseSeconds: 0.3) { _ in true }
        queue.sync { server.start() }
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        defer { listener.invalidate() }

        let log = StateLog()
        let client = XPCHelperClient(callbackQueue: DispatchQueue(label: "test.callbacks")) {
            NSXPCConnection(listenerEndpoint: listener.endpoint)
        }
        client.onState = { log.append($0) }
        client.onLink = { log.append($0) }
        client.start()
        let first = try await eventually { log.last }
        #expect(first.mode == .normal)
        #expect(try await eventually { log.lastLink } == .ready)

        let reply = await withCheckedContinuation { continuation in
            client.setNoSleep(baseVersion: first.baseVersion, duration: 3600) { continuation.resume(returning: $0) }
        }
        #expect(reply?.outcome == .ok)
        #expect(reply?.state.mode == .noSleep)
        #expect(reply?.state.deadline != nil)
        #expect(queue.sync { flag.value })

        // The app goes away: after the lease the daemon returns to Normal on its own.
        client.stop()
        let notice = try await eventually { queue.sync { engine.persisted.mode == .normal ? engine.persisted.notice : nil } }
        #expect(notice == .appGone)
        #expect(queue.sync { flag.value } == false)
    }

    @Test func refusedPeerGetsNoService() async throws {
        let engine = HelperEngine(flag: MemoryFlag(), power: FixedPower(), sleeper: RecordingSleeper(),
                                  store: MemoryStore(), bootSessionUUID: "b")
        let queue = DispatchQueue(label: "test.engine.refused")
        let server = HelperXPCServer(engine: engine, queue: queue) { _ in false }
        queue.sync { server.start() }
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        defer { listener.invalidate() }

        let log = StateLog()
        let client = XPCHelperClient(callbackQueue: DispatchQueue(label: "test.callbacks.refused")) {
            NSXPCConnection(listenerEndpoint: listener.endpoint)
        }
        client.onLink = { log.append($0) }
        client.start()
        defer { client.stop() }
        let link = try await eventually { log.lastLink }
        #expect(link == .unavailable(.notRunning))
        #expect(log.last == nil)
    }

    /// An app of another version keeps its connection open, yet the lease still ends the mode,
    /// and its commands are refused.
    @Test func connectionWithoutAMatchingHelloDoesNotHoldTheLease() async throws {
        let flag = MemoryFlag()
        let engine = HelperEngine(flag: flag, power: FixedPower(), sleeper: RecordingSleeper(),
                                  store: MemoryStore(), bootSessionUUID: "b")
        engine.pause = { _ in }
        let queue = DispatchQueue(label: "test.engine.version")
        let server = HelperXPCServer(engine: engine, queue: queue, leaseSeconds: 0.3) { _ in true }
        queue.sync { server.start() }
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        defer { listener.invalidate() }

        let other = NSXPCConnection(listenerEndpoint: listener.endpoint)
        other.remoteObjectInterface = NSXPCInterface(with: DoppioHelperXPC.self)
        other.resume()
        defer { other.invalidate() }
        let proxy = try #require(other.remoteObjectProxyWithErrorHandler { _ in } as? DoppioHelperXPC)
        let hello = await withCheckedContinuation { continuation in
            proxy.hello(DoppioIDs.protocolVersion + 1) { continuation.resume(returning: $0) }
        }
        #expect(Wire.decode(HelperReply.self, from: hello)?.outcome == .protocolMismatch)
        let command = await withCheckedContinuation { continuation in
            proxy.setNoSleep(baseVersion: 0, durationSeconds: 0) { continuation.resume(returning: $0) }
        }
        #expect(Wire.decode(HelperReply.self, from: command)?.outcome == .protocolMismatch)
        #expect(queue.sync { flag.value } == false)

        // "Bez uśpienia" from a compatible app that then goes away.
        queue.sync { _ = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: nil) }
        queue.sync { server.poke() }
        let notice = try await eventually { queue.sync { engine.persisted.mode == .normal ? engine.persisted.notice : nil } }
        #expect(notice == .appGone)
    }

    /// An app of version 1 meets this helper, whose state has a notice and a blocker: its decoder reads the
    /// mismatch (the codes sit under keys it does not know), its commands are refused, and the flag stays off.
    @Test func aVersion1AppIsToldAnotherVersion() async throws {
        let flag = MemoryFlag()
        let power = FixedPower()
        let engine = HelperEngine(flag: flag, power: power, sleeper: RecordingSleeper(), store: MemoryStore(),
                                  bootSessionUUID: "b")
        engine.pause = { _ in }
        let queue = DispatchQueue(label: "test.engine.version1")
        let server = HelperXPCServer(engine: engine, queue: queue) { _ in true }
        queue.sync { server.start() }
        queue.sync {
            _ = engine.setNoSleep(baseVersion: engine.state.baseVersion, duration: nil)
            engine.leaseExpired()
            power.current = PowerSnapshot(onBattery: true, batteryPercent: 19)
            engine.tick()
        }
        #expect(queue.sync { engine.state.notice } == .appGone)
        #expect(queue.sync { engine.state.enableBlocker } == .batteryBelowEnable(percent: 19, requiredPercent: 25))
        let listener = NSXPCListener.anonymous()
        listener.delegate = server
        listener.resume()
        defer { listener.invalidate() }

        let old = NSXPCConnection(listenerEndpoint: listener.endpoint)
        old.remoteObjectInterface = NSXPCInterface(with: DoppioHelperXPC.self)
        old.resume()
        defer { old.invalidate() }
        let proxy = try #require(old.remoteObjectProxyWithErrorHandler { _ in } as? DoppioHelperXPC)
        let hello = await withCheckedContinuation { continuation in
            proxy.hello(1) { continuation.resume(returning: $0) }
        }
        let reply = try #require(Wire.decode(V1HelperReply.self, from: hello))
        #expect(reply.outcome == .protocolMismatch)
        #expect(reply.state.notice == nil && reply.state.enableBlocker == nil && reply.message == nil)
        let flagBefore = queue.sync { flag.writes.count }
        let command = await withCheckedContinuation { continuation in
            proxy.setNoSleep(baseVersion: reply.state.baseVersion, durationSeconds: 0) { continuation.resume(returning: $0) }
        }
        #expect(Wire.decode(V1HelperReply.self, from: command)?.outcome == .protocolMismatch)
        #expect(queue.sync { flag.value } == false)
        #expect(queue.sync { flag.writes.count } == flagBefore)
    }

    /// This app meets a helper of version 1 (an interrupted install): its frozen reply, Polish notice and
    /// blocker included, reads as another version, not as unreadable, and the app lets go of the connection.
    @Test func aVersion1HelperIsAnotherVersion() async throws {
        let daemon = FakeDaemon(answersHello: true, helloReply: bytes(Version1.mismatchReply))
        let listener = NSXPCListener.anonymous()
        listener.delegate = daemon
        listener.resume()
        defer { listener.invalidate() }

        let log = StateLog()
        let client = XPCHelperClient(callbackQueue: DispatchQueue(label: "test.callbacks.version1")) {
            NSXPCConnection(listenerEndpoint: listener.endpoint)
        }
        client.onState = { log.append($0) }
        client.onLink = { log.append($0) }
        client.start()
        defer { client.stop() }
        #expect(try await eventually { log.lastLink } == .unavailable(.otherVersion))
        #expect(try await eventually { daemon.closed > 0 ? daemon.closed : nil } == 1)
        #expect(log.last == nil)
    }

    @Test func appOfAnotherVersionLetsGo() async throws {
        let daemon = FakeDaemon(answersHello: true)
        let listener = NSXPCListener.anonymous()
        listener.delegate = daemon
        listener.resume()
        defer { listener.invalidate() }

        let log = StateLog()
        let client = XPCHelperClient(callbackQueue: DispatchQueue(label: "test.callbacks.version")) {
            NSXPCConnection(listenerEndpoint: listener.endpoint)
        }
        client.onState = { log.append($0) }
        client.onLink = { log.append($0) }
        client.start()
        defer { client.stop() }
        #expect(try await eventually { log.lastLink } == .unavailable(.otherVersion))
        #expect(try await eventually { daemon.closed > 0 ? daemon.closed : nil } == 1)
        #expect(log.last == nil)
    }

    @Test func silentDaemonIsReportedAfterTheTimeout() async throws {
        let daemon = FakeDaemon(answersHello: false)
        let listener = NSXPCListener.anonymous()
        listener.delegate = daemon
        listener.resume()
        defer { listener.invalidate() }

        let log = StateLog()
        let client = XPCHelperClient(callbackQueue: DispatchQueue(label: "test.callbacks.silent"), helloTimeout: 0.2) {
            NSXPCConnection(listenerEndpoint: listener.endpoint)
        }
        client.onLink = { log.append($0) }
        client.start()
        defer { client.stop() }
        #expect(try await eventually { log.lastLink } == .unavailable(.notResponding))
    }

    @Test func mockClientRunsTheEngineInProcess() async throws {
        let client = InProcessHelperClient.demo()
        let log = StateLog()
        client.onState = { log.append($0) }
        client.start()
        defer { client.stop() }
        let first = try await eventually { log.last }
        let reply = await withCheckedContinuation { continuation in
            client.setNoSleep(baseVersion: first.baseVersion, duration: nil) { continuation.resume(returning: $0) }
        }
        #expect(reply?.state.mode == .noSleep)
    }
}

/// A daemon of another version (its hello says protocolMismatch, in this build's format or in the bytes given),
/// or one that never answers.
final class FakeDaemon: NSObject, NSXPCListenerDelegate, DoppioHelperXPC, @unchecked Sendable {
    private let answersHello: Bool
    private let helloReply: Data?
    private let lock = NSLock()
    private var closedCount = 0
    private var pendingReplies: [(Data) -> Void] = []

    init(answersHello: Bool, helloReply: Data? = nil) {
        self.answersHello = answersHello
        self.helloReply = helloReply
    }

    var closed: Int { lock.withLock { closedCount } }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: DoppioHelperXPC.self)
        connection.exportedObject = self
        connection.invalidationHandler = { [weak self] in self?.lock.withLock { self?.closedCount += 1 } }
        connection.resume()
        return true
    }

    func hello(_ protocolVersion: Int, reply: @escaping (Data) -> Void) {
        guard answersHello else {
            lock.withLock { pendingReplies.append(reply) }   // kept, never called
            return
        }
        if let helloReply { return reply(helloReply) }
        let state = HelperEngine(flag: MemoryFlag(), power: FixedPower(), sleeper: RecordingSleeper(),
                                 store: MemoryStore(), bootSessionUUID: "fake").state
        reply(Wire.data(HelperReply(outcome: .protocolMismatch, state: state)))
    }

    func setNoSleep(baseVersion: Int, durationSeconds: Double, reply: @escaping (Data) -> Void) {}
    func setNormal(_ reply: @escaping (Data) -> Void) {}
    func restoreForeignFlag(_ reply: @escaping (Data) -> Void) {}
}
