import AppKit
import DoppioCore
import DoppioMenu
import Foundation

/// Where a command came from: after a failure from the time window the alert is a sheet on that window.
enum CommandOrigin {
    case menu
    case limitWindow
}

/// The app's state: the helper as the app knows it (HelperSession: the daemon's state, the link, LocalFacts),
/// the time window's draft and the commands (CommandRunner). The mode and the limit live in the daemon, so
/// restarting the app loses nothing but the draft. The decisions are DoppioMenu's; this class wires them to the
/// client, the main queue, the pasteboard and UserDefaults. Every change calls onVisualChange; MenuContent turns
/// the state into the menu.
@MainActor
final class AppModel {
    private var session: HelperSession
    /// The time window's value, kept after "Cancel" until a commit, a mode change or quitting.
    var draft: ClockTime?

    var onVisualChange: (() -> Void)?
    var onAlert: ((AlertContent, CommandOrigin) -> Void)?
    /// Text for VoiceOver; true: high priority.
    var onAnnounce: ((String, Bool) -> Void)?
    /// Stay Awake turned on or off: the time window closes and the draft is gone.
    var onModeChanged: (() -> Void)?

    /// `--mock-helper`: the header and the icon's description say so.
    let isDemo: Bool
    private let client: HelperClient
    private let defaults: UserDefaults
    /// The language and formats.
    private let text: MenuText
    private let runner: CommandRunner
    private var graceEnd: DispatchWorkItem?

    private static let lastLimitKey = "lastLimitMinutes"

    init(client: HelperClient, text: MenuText, defaults: UserDefaults = .standard, isDemo: Bool = false) {
        self.client = client
        self.text = text
        self.defaults = defaults
        self.isDemo = isDemo
        session = HelperSession(startedAt: Date(), text: text)
        runner = CommandRunner { delay, body in
            let block = MainQueueBlock(body)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { block.run() }
        }
        client.onState = { [weak self] state in MainActor.assumeIsolated { self?.apply(state) } }
        client.onLink = { [weak self] link in MainActor.assumeIsolated { self?.setLink(link) } }
        scheduleGraceEnd()
    }

    /// The daemon's last state; nil while the link is not ready.
    var helper: HelperState? { session.state }
    var link: HelperLink { session.link }
    var isNoSleep: Bool { session.isNoSleep }
    /// When the command in flight was sent; nil once it is answered or its time limit has passed.
    var busySince: Date? { runner.busySince }

    /// Quitting turns Stay Awake off first, also while a command that may turn it on has no answer yet (past its
    /// time limit too). The same rule gives "Quit Doppio" its subtitle.
    var endsModeOnQuit: Bool { menuInput(now: Date()).endsModeOnQuit }

    /// The last limit set in the time window, in minutes (0: none yet).
    var lastLimitMinutes: Int { defaults.integer(forKey: Self.lastLimitKey) }

    /// Everything the status item and the menu show now.
    func content(now: Date = Date()) -> MenuContent {
        MenuContent.make(menuInput(now: now))
    }

    /// What the time window needs; nil while the mode is unknown.
    var limitContext: LimitPanel.Context? {
        guard link == .ready, let helper else { return nil }
        return LimitPanel.Context(noSleep: helper.mode == .noSleep, deadline: helper.deadline, canCommit: busySince == nil)
    }

    /// The time window's first value: the draft, the current end, or the last limit from now.
    func limitWindowStart(now: Date = Date()) -> ClockTime {
        MenuText.windowStart(draft: draft, currentEnd: isNoSleep ? helper?.deadline : nil,
                             lastLimitMinutes: lastLimitMinutes, now: now, calendar: text.calendar)
    }

    // MARK: From the helper

    func apply(_ state: HelperState) {
        handle(session.receive(state, now: Date()))
    }

    func setLink(_ link: HelperLink) {
        handle(session.setLink(link, now: Date()))
    }

    // MARK: From the menu and the windows

    func perform(_ command: MenuCommand) {
        switch command {
        case .start(let duration): start(duration: duration)
        case .stop: stop()
        case .setLimit(let duration): setLimit(duration: duration)
        case .extendLimit: extendLimit()
        case .removeLimit: setLimit(duration: nil)
        case .dismissNotice: dismissNotice()
        case .restoreForeignFlag: restoreForeignFlag()
        case .copyRecoveryCommand: copyRecoveryCommand()
        // The windows belong to the app delegate.
        case .showLimitWindow, .showRecoveryGuide: break
        }
    }

    /// One command, also with a limit ("For 2 Hours").
    func start(duration: TimeInterval?) {
        guard let helper, link == .ready, helper.mode == .normal else { return }
        send(.enable) { $0.setNoSleep(baseVersion: helper.baseVersion, duration: duration, completion: $1) }
    }

    func stop() {
        guard link == .ready, isNoSleep else { return }
        send(.disable) { $0.setNormal(completion: $1) }
    }

    /// With Stay Awake on only the deadline changes; nil removes the limit.
    func setLimit(duration: TimeInterval?) {
        guard let helper, link == .ready, helper.mode == .noSleep else { return }
        send(.changeLimit) { $0.setNoSleep(baseVersion: helper.baseVersion, duration: duration, completion: $1) }
    }

    func extendLimit() {
        guard let deadline = helper?.deadline, isNoSleep else { return }
        setLimit(duration: MenuText.extendedDuration(deadline: deadline, now: Date()))
    }

    /// The time window's "Turn On" / "Change": until the chosen time today, or tomorrow. `done(true)` closes it.
    func commitDraft(_ time: ClockTime, done: @escaping (Bool) -> Void) {
        guard let helper, link == .ready else { return }
        let now = Date()
        let duration = MenuText.windowTarget(time, now: now, calendar: text.calendar).timeIntervalSince(now)
        let kind: CommandKind = helper.mode == .noSleep ? .changeLimit : .enable
        send(kind, origin: .limitWindow, { $0.setNoSleep(baseVersion: helper.baseVersion, duration: duration, completion: $1) },
             then: { [weak self] ok in
                 if ok {
                     self?.draft = nil
                     self?.defaults.set(Int((duration / 60).rounded()), forKey: Self.lastLimitKey)
                 }
                 done(ok)
             })
    }

    /// Clearing a notice is setNormal with Stay Awake off: never while a command (maybe turning it on) runs.
    func dismissNotice() {
        guard link == .ready, helper?.mode == .normal, helper?.notice != nil else { return }
        send(.dismissNotice) { $0.setNormal(completion: $1) }
    }

    func restoreForeignFlag() {
        guard link == .ready, helper?.mode == .normal else { return }
        send(.restoreForeignFlag) { $0.restoreForeignFlag(completion: $1) }
    }

    /// Only the clipboard; the helper is not involved.
    func copyRecoveryCommand() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(MenuText.recoveryCommand, forType: .string)
        onAnnounce?(text.copiedAnnouncement(MenuText.recoveryCommand), false)
    }

    /// The menu opened: the icon's dot goes off.
    func markMenuOpened() {
        guard session.menuOpened() else { return }
        onVisualChange?()
    }

    func noteWillSleep() {
        session.willSleep(now: Date())
    }

    /// The clock jumped: countdowns, badges and the grace period catch up.
    func noteDidWake() {
        onVisualChange?()
    }

    /// Turns Stay Awake off before quitting; `finish` runs once, on the daemon's answer or after two seconds.
    func endModeForQuit(then finish: @escaping @MainActor () -> Void) {
        let once = OnceAction(finish)
        client.setNormal { _ in MainActor.assumeIsolated { once.run() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { once.run() } }
    }

    // MARK: Internals

    private func menuInput(now: Date) -> MenuInput {
        session.menuInput(now: now, isDemo: isDemo, busySince: runner.busySince, awaitingReply: runner.awaitingReply)
    }

    /// Carries out what the session decided, in its order; the grace timer follows the link.
    private func handle(_ effects: HelperSession.Effects) {
        if effects.modeChanged {
            draft = nil
            onModeChanged?()
        }
        for announcement in effects.announcements { onAnnounce?(announcement.text, announcement.high) }
        scheduleGraceEnd()
        if effects.refresh { onVisualChange?() }
    }

    /// One command at a time, each with the runner's 10 s limit. Success is announced, a failure ends in an
    /// alert; an answer after the limit only brings its state.
    private func send(_ kind: CommandKind, origin: CommandOrigin = .menu,
                      _ command: @escaping (HelperClient, @escaping (HelperReply?) -> Void) -> Void,
                      then: ((Bool) -> Void)? = nil) {
        let client = self.client
        let sent = runner.run({ reply in command(client, reply) },
                              late: { [weak self] reply in MainActor.assumeIsolated { self?.answeredLate(reply) } },
                              finish: { [weak self] result in
                                  MainActor.assumeIsolated { self?.finished(kind, origin, result, then) }
                              })
        guard sent, busySince != nil else { return }
        onVisualChange?()
        // "Waiting for the helper…" once the command takes longer than a second.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.busySince != nil else { return }
                self.onVisualChange?()
            }
        }
    }

    private func finished(_ kind: CommandKind, _ origin: CommandOrigin, _ result: CommandRunner.Result,
                          _ then: ((Bool) -> Void)?) {
        let outcome = session.finished(kind, result, now: Date())
        handle(outcome.effects)
        if let alert = outcome.alert { onAlert?(alert, origin) }
        then?(outcome.ok)
        onVisualChange?()
    }

    /// The answer to a command past its time limit: its state (nil: it failed after all). Either way the command
    /// no longer awaits an answer, so the quit item's subtitle may go.
    private func answeredLate(_ reply: HelperReply?) {
        var effects = HelperSession.Effects()
        if let reply { effects = session.receive(reply, now: Date()) }
        effects.refresh = true
        handle(effects)
    }

    /// A one-off timer at the end of the grace period refreshes the icon and the menu, and announces a link
    /// problem that shows from then on.
    private func scheduleGraceEnd() {
        graceEnd?.cancel()
        graceEnd = nil
        guard let until = session.graceEnd(after: Date()) else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.handle(self.session.graceEnded(now: Date()))
            }
        }
        graceEnd = work
        DispatchQueue.main.asyncAfter(deadline: .now() + until.timeIntervalSinceNow + 0.05, execute: work)
    }
}

/// The runner lives on the main queue and its delays run there, so its block may cross to GCD.
private struct MainQueueBlock: @unchecked Sendable {
    let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }
}

@MainActor
private final class OnceAction {
    private var action: (@MainActor () -> Void)?

    init(_ action: @escaping @MainActor () -> Void) { self.action = action }

    func run() {
        let action = self.action
        self.action = nil
        action?()
    }
}
