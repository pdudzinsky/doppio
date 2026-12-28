import DoppioCore
import Foundation

/// A command after the program's name (`/Applications/Doppio.app/Contents/MacOS/Doppio sleep`), for Terminal,
/// scripts and agents such as Claude Code (integrations/claude-code). It asks the helper, prints one line and exits;
/// the menu bar app takes no part in it. No command turns Stay Awake on. The answers are in English only, like the
/// installer's.
public enum TerminalCommand: String, CaseIterable, Sendable {
    /// Ends Stay Awake in two minutes, or at a given time. The helper then puts a Mac with a closed lid to sleep.
    case sleep
    /// Takes `sleep` back: the limit from before it, unless that is sooner.
    case cancel
    /// What the top of the menu says, and whether the lid is closed.
    case status

    /// What the arguments after the program's name ask for.
    public enum Request: Equatable, Sendable {
        /// The menu bar app: no arguments, or options, its own and those macOS adds.
        case app
        /// `at`: the time after `sleep`, if there is one.
        case command(TerminalCommand, at: ClockTime? = nil)
        case help
        /// Anything else is refused: a typo must not start a second Doppio.
        case misuse
    }

    public static func request(_ arguments: [String]) -> Request {
        guard let first = arguments.first else { return .app }
        if ["help", "--help", "-h"].contains(first) { return .help }
        if first.hasPrefix("-") { return .app }
        guard let command = TerminalCommand(rawValue: first) else { return .misuse }
        if arguments.count == 1 { return .command(command) }
        guard command == .sleep, arguments.count == 2, let time = ClockTime(arguments[1]) else { return .misuse }
        return .command(.sleep, at: time)
    }

    public static let usage = """
        Usage: Doppio <command>

          sleep         end Stay Awake in 2 minutes; if the lid is closed, the Mac then goes to sleep
          sleep HH:MM   the same, but the next time the clock shows HH:MM, from 00:00 to 23:59
          cancel        take that back: Stay Awake gets the time limit it had before, unless that is sooner
          status        say whether Stay Awake is on, and until when

        Without a command, Doppio opens in the menu bar.
        """
}

/// What a command prints, and the program's exit code.
public struct TerminalAnswer: Equatable, Sendable {
    /// Zero: the command did its job. The codes from 64 up are those of sysexits.h.
    public enum Code: Int32, Sendable {
        case done = 0
        /// Nothing changed: Stay Awake is off, or there is nothing to cancel.
        case nothingToDo = 1
        /// EX_USAGE
        case misuse = 64
        /// EX_UNAVAILABLE: the helper cannot be reached.
        case noHelper = 69
        /// EX_TEMPFAIL: no answer to a change, or the state changed twice at the same moment.
        case tryAgain = 75
        /// EX_PROTOCOL: a helper of another version.
        case otherVersion = 76
    }

    public var text: String
    public var code: Code

    /// With plain spaces: the menu's no-break ones only get in the way of a script.
    public init(_ text: String, _ code: Code) {
        self.text = text.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
        self.code = code
    }
}

/// What `sleep` changed, kept for `cancel`: the helper knows only the current end.
public struct MovedEnd: Equatable, Sendable {
    /// The end `sleep` set, exactly as the helper gave it: one from the menu for the same time is milliseconds apart.
    /// `cancel` works only while it is still the current one.
    public var end: Date
    /// The end from before, or from before the first of several `sleep`s; nil: no time limit.
    public var before: Date?

    public init(end: Date, before: Date?) {
        self.end = end
        self.before = before
    }

    /// As it is kept in the app's settings.
    public init?(_ saved: [String: Any]?) {
        guard let end = saved?["end"] as? Date else { return nil }
        self.init(end: end, before: saved?["before"] as? Date)
    }

    public var saved: [String: Any] {
        var saved: [String: Any] = ["end": end]
        saved["before"] = before
        return saved
    }
}

public protocol MovedEndStoring: AnyObject {
    var movedEnd: MovedEnd? { get set }
}

/// Doppio's settings, which `make uninstall` removes. They are named here because a program started through a symbolic
/// link does not know its bundle, and would get settings of its own.
public final class SettingsMemory: MovedEndStoring {
    private let key = "movedEnd" as CFString
    private let app: CFString

    public init(app: String = DoppioIDs.appBundleID) { self.app = app as CFString }

    public var movedEnd: MovedEnd? {
        get { MovedEnd(CFPreferencesCopyAppValue(key, app) as? [String: Any]) }
        set {
            CFPreferencesSetAppValue(key, newValue?.saved as CFDictionary?, app)
            CFPreferencesAppSynchronize(app)   // the program exits right away
        }
    }
}

/// Runs one command: waits for the helper's first state, moves the end of Stay Awake at most once and finishes once.
/// Not thread-safe: the client's callbacks and `delay` arrive on the queue it runs on (the program: the main queue).
public final class TerminalRun {
    /// From `sleep` to the end of Stay Awake, at least: time for the answer to reach a phone, and for a change of mind.
    public static let leadTime: TimeInterval = 120
    /// The helper takes no shorter limit.
    private static let shortestLimit: TimeInterval = 60

    private let command: TerminalCommand
    private let time: ClockTime?
    private let client: HelperClient
    private let memory: MovedEndStoring
    private let text: MenuText
    private let lid: () -> (closed: Bool, causesSleep: Bool)
    private let clock: () -> Date
    private let runner: CommandRunner
    private let finish: (TerminalAnswer) -> Void
    /// The first state or link problem has come; from then on only the answer to a change counts.
    private var underWay = false

    /// `time` is for `sleep`. `lid` is read as the helper reads it (Clamshell). `locale` gives only the 12- or 24-hour
    /// clock.
    public init(_ command: TerminalCommand, at time: ClockTime?, client: HelperClient, memory: MovedEndStoring,
                locale: Locale = .autoupdatingCurrent, calendar: Calendar = .autoupdatingCurrent,
                lid: @escaping () -> (closed: Bool, causesSleep: Bool), clock: @escaping () -> Date = Date.init,
                delay: @escaping CommandRunner.Delay, finish: @escaping (TerminalAnswer) -> Void) {
        self.command = command
        self.time = time
        self.client = client
        self.memory = memory
        var english = Locale.Components(identifier: "en")
        english.hourCycle = locale.hourCycle
        text = MenuText(.en, locale: Locale(components: english), calendar: calendar)
        self.lid = lid
        self.clock = clock
        runner = CommandRunner(clock: clock, delay: delay)
        self.finish = finish
    }

    public func start() {
        // The client keeps these closures, and with them this run, until `end`.
        client.onLink = { [self] link in
            guard !underWay, case .unavailable(let problem) = link else { return }
            underWay = true
            end(unreachable(problem))
        }
        client.onState = { [self] state in
            guard !underWay else { return }
            underWay = true
            act(on: state)
        }
        client.start()
    }

    /// `again`: the state changed while the first try was on its way, and this is the new one.
    private func act(on state: HelperState, again: Bool = false) {
        switch command {
        case .sleep: sleep(state, again: again)
        case .cancel: cancel(state, again: again)
        case .status: end(TerminalAnswer(status(state), .done))
        }
    }

    private func end(_ answer: TerminalAnswer) {
        client.onLink = nil
        client.onState = nil
        client.stop()
        finish(answer)
    }

    // MARK: The commands

    private func sleep(_ state: HelperState, again: Bool) {
        guard state.mode == .noSleep else {
            return end(TerminalAnswer("Nothing changed. \(status(state))", .nothingToDo))
        }
        let now = clock(), soonest = now.addingTimeInterval(Self.leadTime)
        let wish = time?.next(after: now, calendar: text.calendar)
        let target = max(wish ?? soonest, soonest)
        // An end from the wish to the target will do: repeating `sleep` must not push it away. Without a time, any sooner
        // one does. The second on both sides is for the helper, which counts from the moment it gets a limit.
        if let end = state.deadline, end > (wish ?? .distantPast) - 1, end < target + 1 {
            return self.end(TerminalAnswer("Stay Awake already ends at \(day(end)). \(afterwards(end, state.power))", .done))
        }
        // The first of several `sleep`s in a row knows the end from before.
        let before = memory.movedEnd?.end == state.deadline ? memory.movedEnd?.before : state.deadline
        move(state, to: target.timeIntervalSince(now), again: again) { [self] new in
            let end = new.deadline ?? target
            memory.movedEnd = MovedEnd(end: end, before: before)
            let left = text.countdown(end.timeIntervalSince(clock())).spoken
            return TerminalAnswer("Stay Awake ends at \(day(end)), in \(left). \(afterwards(end, new.power))", .done)
        }
    }

    private func cancel(_ state: HelperState, again: Bool) {
        guard state.mode == .noSleep, let end = state.deadline else {
            return self.end(TerminalAnswer("Nothing to cancel. \(status(state))", .nothingToDo))
        }
        let later = "To stay awake longer, give “Doppio sleep” a later time."
        guard let change = memory.movedEnd, change.end == end else {
            return self.end(TerminalAnswer("Nothing to cancel: there is no record that “Doppio sleep” set this end. "
                                           + "\(later) \(status(state))", .nothingToDo))
        }
        // `sleep` with a time can have moved the end later. Taking it back must not put the Mac to sleep sooner.
        let limit = change.before?.timeIntervalSince(clock())
        if let before = change.before, let limit, before <= end || limit < Self.shortestLimit {
            return self.end(TerminalAnswer("Nothing changed: the time limit from before, \(text.time(before)), is no later. "
                                           + "\(later) \(status(state))", .nothingToDo))
        }
        move(state, to: limit, again: again) { [self] new in
            TerminalAnswer("Canceled. \(text.announcement(.changeLimit, state: new, now: clock()))", .done)
        }
    }

    /// Moves the end of Stay Awake. `state` has it on; if it has ended since, the helper answers `conflict` to that
    /// state's version instead of turning it on again. After a conflict the command decides anew, once.
    private func move(_ state: HelperState, to limit: TimeInterval?, again: Bool,
                      then done: @escaping (HelperState) -> TerminalAnswer) {
        runner.run({ [client] in client.setNoSleep(baseVersion: state.baseVersion, duration: limit, completion: $0) },
                   late: { _ in }, finish: { [self] result in
            guard case .reply(let reply) = result else {
                return end(TerminalAnswer("\(text.linkAnnouncement(.notResponding)) The change may still go through: "
                                          + "check with “Doppio status”.", .tryAgain))
            }
            switch reply.outcome {
            case .ok: end(done(reply.state))
            case .conflict where !again: act(on: reply.state, again: true)
            case .conflict: end(TerminalAnswer(text.words.conflict, .tryAgain))
            case .refused: end(TerminalAnswer(text.refusal(reply.refusal).text, .nothingToDo))
            case .protocolMismatch: end(unreachable(.otherVersion))
            }
        })
    }

    // MARK: The answers

    /// The top of the menu in one line, as VoiceOver reads it, and the lid as it is now.
    private func status(_ state: HelperState) -> String {
        let menu = MenuContent.make(MenuInput(state: state, link: .ready, now: clock(), text: text))
        let lid = lid()
        // With Stay Awake off the menu says that the Mac sleeps when the lid closes. This one is closed and awake.
        let awake = state.mode == .normal && lid.closed && !lid.causesSleep
        return "\(menu.header.spoken) The lid is \(lid.closed ? "closed" : "open")"
            + (awake ? ", but an external display or another app keeps this Mac awake." : ".")
    }

    /// "23:30", "07:00 tomorrow". No end of `sleep` is further ahead.
    private func day(_ end: Date) -> String {
        text.time(end) + (text.calendar.isDate(end, inSameDayAs: clock()) ? "" : " tomorrow")
    }

    /// What the Mac does once Stay Awake has ended, by the helper's own rule (HelperEngine.lidClosedRule). Sleep of an
    /// idle Mac is no promise: apps can prevent it, and the Claude app is one of them. With more than the lead time
    /// left, the lid can still change. The battery can run low before the end: the menu warns by the same estimate.
    private func afterwards(_ end: Date, _ power: PowerSnapshot) -> String {
        let lid = lid(), now = clock(), later = end.timeIntervalSince(now) > Self.leadTime
        let then: String
        if !lid.closed {
            then = (later ? "The lid is open now. If it is closed by then, this Mac goes to sleep; if not, it sleeps when "
                          : "The lid is open, so this Mac then sleeps when ")
                + "you close the lid, or once it is idle, unless an external display, an app or a setting prevents that."
        } else if !lid.causesSleep {
            then = "An external display or another app keeps this Mac awake with the lid closed"
                + (later ? ". If that is still so then, it sleeps only " : ", so it then sleeps only ")
                + "once it is idle, unless an app or a setting prevents that."
        } else {
            then = later ? "If the lid is still closed, this Mac then goes to sleep." : "This Mac then goes to sleep."
        }
        guard let cutoff = MenuText.batteryCutoff(power, before: end, now: now) else { return then }
        return "\(then) The battery will probably end Stay Awake sooner, around \(day(max(cutoff, now))), unless you "
            + "connect power."
    }

    private func unreachable(_ problem: LinkProblem) -> TerminalAnswer {
        let what = text.words.title(problem)
        switch problem {
        case .notRunning: return TerminalAnswer("\(what), or a sandbox keeps this command away from it.", .noHelper)
        case .notResponding: return TerminalAnswer("\(what).", .noHelper)
        case .otherVersion, .unreadable: return TerminalAnswer("\(what). \(text.words.reinstall)", .otherVersion)
        }
    }
}
