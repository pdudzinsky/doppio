import DoppioCore
import Foundation

/// What only the app knows about the helper's state over time: when a notice arrived and whether the menu
/// has shown it since, which limit expired, and the grace period of the link. AppModel keeps one and feeds
/// it every state, link change and sleep; MenuContent reads it.
public struct LocalFacts: Equatable, Sendable {
    /// The icon's dot: a notice appeared or changed, and the menu has not been opened since.
    public private(set) var noticeUnread = false
    /// When the current notice arrived; nil when unknown (it was there in the first state after launch).
    public private(set) var noticeAt: Date?
    /// The end of a limit the app saw expire.
    public private(set) var limitEndedAt: Date?
    /// Until when "not running" and "not responding" still look like connecting.
    public private(set) var linkGraceUntil: Date?

    private var lastNotice: HelperState.Notice?
    private var lastMode: HelperState.Mode?
    /// The last deadline seen with Stay Awake on, kept across a lost link.
    private var lastKnownDeadline: Date?
    private var sawState = false
    /// The link went away and no state has come since.
    private var linkLost = false
    private var linkLostWhileOnAt: Date?
    private var sleptWhileOnAt: Date?

    /// What a new state changed, for the callers that react to it.
    public struct Changes: Equatable, Sendable {
        /// A notice appeared or changed after the first state (VoiceOver announces it).
        public var newNotice = false
        /// Stay Awake turned on or off, also across a lost link (the time window closes).
        public var modeChanged = false
    }

    /// The grace period starts with the app.
    public init(startedAt: Date) {
        linkGraceUntil = startedAt.addingTimeInterval(LinkView.grace)
    }

    /// The link changed. Losing a ready link starts a new grace period, and remembers when it happened if
    /// Stay Awake was on: a notice in the first state after the link returns dates from then.
    public mutating func linkChanged(wasReady: Bool, isReady: Bool, noSleep: Bool, now: Date) {
        guard wasReady, !isReady else { return }
        linkGraceUntil = now.addingTimeInterval(LinkView.grace)
        linkLost = true
        if noSleep { linkLostWhileOnAt = now }
    }

    /// A state from the helper.
    public mutating func received(_ state: HelperState, now: Date) -> Changes {
        var changes = Changes()
        let first = !sawState
        let afterLoss = linkLost
        sawState = true
        linkLost = false
        if let lastMode, lastMode != state.mode { changes.modeChanged = true }
        lastMode = state.mode

        if state.mode == .noSleep {
            lastKnownDeadline = state.deadline
            limitEndedAt = nil
        } else {
            // The daemon ends an expired limit without a notice; a deadline (also one from before a lost
            // link) that has passed says that this is what happened.
            if state.notice == nil, let deadline = lastKnownDeadline, deadline <= now.addingTimeInterval(5) {
                limitEndedAt = deadline
            }
            lastKnownDeadline = nil
        }

        if state.notice != lastNotice {
            lastNotice = state.notice
            if state.notice != nil {
                noticeUnread = true
                noticeAt = first ? nil : sleptWhileOnAt ?? (afterLoss ? linkLostWhileOnAt : nil) ?? now
                changes.newNotice = !first
            } else {
                noticeUnread = false
                noticeAt = nil
            }
        }
        // A sleep counts only between the last state with Stay Awake on and the next state with it off.
        sleptWhileOnAt = nil
        if afterLoss { linkLostWhileOnAt = nil }
        return changes
    }

    /// The Mac goes to sleep (NSWorkspace). With Stay Awake on, that time dates a notice that follows.
    public mutating func willSleep(noSleep: Bool, now: Date) {
        if noSleep { sleptWhileOnAt = now }
    }

    /// The menu opened: the dot goes off.
    public mutating func menuOpened() {
        noticeUnread = false
    }
}
