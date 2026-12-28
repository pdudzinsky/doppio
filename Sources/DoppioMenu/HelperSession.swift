import DoppioCore
import Foundation

/// The helper as the app knows it over time, without timers, queues or AppKit: the daemon's last state, the
/// link, what only the app knows (LocalFacts) and which link problem VoiceOver has heard. AppModel feeds it what
/// the client and the command runner report, carries out the effects it returns and asks it when the menu must
/// refresh on its own.
public struct HelperSession: Sendable {
    /// The daemon's last state; nil while the link is not ready (the mode is unknown then).
    public private(set) var state: HelperState?
    public private(set) var link: HelperLink = .connecting
    public private(set) var facts: LocalFacts
    /// The language and formats of the menu, the alerts and the announcements.
    public let text: MenuText
    private var announcedProblem: LinkProblem?

    /// What the app does after an event, in this order.
    public struct Effects: Equatable, Sendable {
        /// Stay Awake turned on or off: the time window closes and its draft goes.
        public var modeChanged = false
        /// For VoiceOver.
        public var announcements: [Announcement] = []
        /// The icon and the menu show something new.
        public var refresh = false

        public init(modeChanged: Bool = false, announcements: [Announcement] = [], refresh: Bool = false) {
            self.modeChanged = modeChanged
            self.announcements = announcements
            self.refresh = refresh
        }
    }

    public struct Announcement: Equatable, Sendable {
        public var text: String
        /// A new notice; everything else is medium priority.
        public var high: Bool

        public init(_ text: String, high: Bool = false) {
            self.text = text
            self.high = high
        }
    }

    /// What a finished command leaves behind: whether it worked, what its reply changed (with the announcement
    /// of success) and the alert after a failure.
    public struct CommandOutcome: Equatable, Sendable {
        public var ok: Bool
        public var effects: Effects
        public var alert: AlertContent?
    }

    /// The grace period starts with the app.
    public init(startedAt: Date, text: MenuText) {
        facts = LocalFacts(startedAt: startedAt)
        self.text = text
    }

    public var isNoSleep: Bool { state?.mode == .noSleep }

    /// The link as the menu shows it at `now`.
    public func linkView(now: Date) -> LinkView {
        LinkView(link: link, graceUntil: facts.linkGraceUntil, now: now)
    }

    /// Everything MenuContent needs at `now`, with what the command runner knows.
    public func menuInput(now: Date, isDemo: Bool, busySince: Date?, awaitingReply: Bool) -> MenuInput {
        MenuInput(state: state, link: linkView(now: now), isDemo: isDemo, noticeUnread: facts.noticeUnread,
                  noticeAt: facts.noticeAt, limitEndedAt: facts.limitEndedAt, busySince: busySince,
                  awaitingReply: awaitingReply, now: now, text: text)
    }

    // MARK: From the helper

    /// A state pushed by the daemon or carried by a reply. Without a ready link it is dropped: a late reply must
    /// not bring back a state the link no longer vouches for.
    public mutating func receive(_ state: HelperState, now: Date) -> Effects {
        guard link == .ready else { return Effects() }
        self.state = state
        let changes = facts.received(state, now: now)
        var effects = Effects(modeChanged: changes.modeChanged, refresh: true)
        if changes.newNotice, let notice = state.notice {
            effects.announcements.append(Announcement(text.noticeAnnouncement(notice), high: true))
        }
        return effects
    }

    /// A command's reply, on time or late: its state, or the link when the helper speaks another version.
    public mutating func receive(_ reply: HelperReply, now: Date) -> Effects {
        reply.outcome == .protocolMismatch
            ? setLink(.unavailable(.otherVersion), now: now)
            : receive(reply.state, now: now)
    }

    /// The client reports the link. The same link again changes nothing (no new grace period, no announcement).
    public mutating func setLink(_ link: HelperLink, now: Date) -> Effects {
        guard link != self.link else { return Effects() }
        facts.linkChanged(wasReady: self.link == .ready, isReady: link == .ready, noSleep: isNoSleep, now: now)
        self.link = link
        if link == .ready {
            announcedProblem = nil
        } else {
            // The mode is unknown now, and the daemon may have restored sleep on its way out. The next hello
            // brings the real state back.
            state = nil
        }
        return Effects(announcements: announceProblem(now: now), refresh: true)
    }

    /// A command finished with the runner's result.
    public mutating func finished(_ kind: CommandKind, _ result: CommandRunner.Result, now: Date) -> CommandOutcome {
        var effects = Effects(refresh: true)
        var ok = false
        if case .reply(let reply) = result {
            effects = receive(reply, now: now)
            effects.refresh = true
            ok = reply.outcome == .ok
            if ok {
                effects.announcements.append(Announcement(text.announcement(kind, state: reply.state, now: now)))
            }
        }
        return CommandOutcome(ok: ok, effects: effects, alert: text.alert(kind, result))
    }

    // MARK: Time

    /// When the menu must refresh on its own: the end of the grace period, while it is still ahead. A link
    /// problem shows only from then on, and nothing else would redraw the icon with the menu closed.
    public func graceEnd(after now: Date) -> Date? {
        guard let until = facts.linkGraceUntil, until > now else { return nil }
        return until
    }

    /// The grace period ended: a link problem that shows now is announced (once until the link is ready again).
    public mutating func graceEnded(now: Date) -> Effects {
        Effects(announcements: announceProblem(now: now), refresh: true)
    }

    private mutating func announceProblem(now: Date) -> [Announcement] {
        guard case .problem(let problem) = linkView(now: now), announcedProblem != problem else { return [] }
        announcedProblem = problem
        return [Announcement(text.linkAnnouncement(problem))]
    }

    // MARK: The app

    /// The menu opened: the icon's dot goes off. True when that changed something.
    public mutating func menuOpened() -> Bool {
        guard facts.noticeUnread else { return false }
        facts.menuOpened()
        return true
    }

    /// The Mac goes to sleep (NSWorkspace).
    public mutating func willSleep(now: Date) {
        facts.willSleep(noSleep: isNoSleep, now: now)
    }
}
