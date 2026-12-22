import DoppioCore
import Foundation

/// Sends one helper command at a time and gives it a time limit. Every command gets an identifier: its
/// completion runs exactly once, with the reply or with `.noAnswer` when the limit passes first; an answer that
/// arrives after the limit goes to `late`, so the caller applies its state and nothing more. Only the first
/// answer to a command counts.
/// The clock and the delay are injected (tests drive them by hand). Not thread-safe: call it from one queue,
/// the one the replies and the delays arrive on (the app: the main queue).
public final class CommandRunner {
    public enum Result: Equatable, Sendable {
        case reply(HelperReply)
        /// No reply: the client had no connection, or the time limit passed.
        case noAnswer
    }

    /// Runs `body` after the interval, on the runner's queue.
    public typealias Delay = (TimeInterval, @escaping () -> Void) -> Void

    public static let timeLimit: TimeInterval = 10

    private let limit: TimeInterval
    private let clock: () -> Date
    private let delay: Delay
    private var lastID = 0
    private var running: (id: Int, since: Date)?
    /// Commands sent whose answer has not come yet, also past their time limit.
    private var unanswered: Set<Int> = []

    public init(timeLimit: TimeInterval = CommandRunner.timeLimit, clock: @escaping () -> Date = Date.init,
                delay: @escaping Delay) {
        self.limit = timeLimit
        self.clock = clock
        self.delay = delay
    }

    /// When the command in flight was sent; nil when none is (also once its time limit has passed).
    public var busySince: Date? { running?.since }

    /// A command was sent and its answer has not come, also after its time limit: the helper may still carry
    /// it out, so it may still turn Stay Awake on.
    public var awaitingReply: Bool { !unanswered.isEmpty }

    /// Sends `command` unless another one is in flight (then returns false and does nothing).
    /// `send` calls the helper and hands it the reply callback. `late` gets the answer to a command whose time
    /// limit had passed: its reply, or nil when it failed after all.
    @discardableResult
    public func run(_ send: (@escaping (HelperReply?) -> Void) -> Void,
                    late: @escaping (HelperReply?) -> Void,
                    finish: @escaping (Result) -> Void) -> Bool {
        guard running == nil else { return false }
        lastID += 1
        let id = lastID
        running = (id, clock())
        unanswered.insert(id)
        delay(limit) { [weak self] in
            guard let self, self.running?.id == id else { return }
            self.running = nil
            finish(.noAnswer)
        }
        send { [weak self] reply in
            guard let self, self.unanswered.remove(id) != nil else { return }
            guard self.running?.id == id else { return late(reply) }
            self.running = nil
            finish(reply.map(Result.reply) ?? .noAnswer)
        }
        return true
    }
}
