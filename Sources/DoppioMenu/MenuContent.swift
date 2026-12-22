import DoppioCore
import Foundation

/// The helper link as the menu shows it. A problem that may pass on its own (not running, not responding)
/// looks like connecting for the grace period after the app starts and after each loss of the link; another
/// version and an unreadable answer show at once.
public enum LinkView: Equatable, Sendable {
    case connecting
    case ready
    case problem(LinkProblem)

    public static let grace: TimeInterval = 10

    public init(link: HelperLink, graceUntil: Date?, now: Date) {
        let inGrace = graceUntil.map { now < $0 } ?? false
        switch link {
        case .ready:
            self = .ready
        case .connecting:
            // The client answers within its 5 s hello timeout; connecting never outlasts the grace period.
            self = inGrace ? .connecting : .problem(.notResponding)
        case .unavailable(let problem):
            switch problem {
            case .otherVersion, .unreadable: self = .problem(problem)
            case .notRunning, .notResponding: self = inGrace ? .connecting : .problem(problem)
            }
        }
    }
}

/// Everything MenuContent depends on: the daemon's state, the link, what only the app knows, and the language
/// and formats to word it in.
public struct MenuInput: Sendable {
    /// Nil while the link is not ready: the mode is unknown then.
    public var state: HelperState?
    public var link: LinkView
    /// `--mock-helper`.
    public var isDemo: Bool
    /// The icon's dot: a notice arrived (or changed) and the menu has not been opened since.
    public var noticeUnread: Bool
    /// When the notice arrived, as far as the app can tell; nil when unknown.
    public var noticeAt: Date?
    /// The end of a limit the app saw expire; shown for 12 hours while Stay Awake is off and there is no notice.
    public var limitEndedAt: Date?
    /// When the command in flight was sent (nil once its time limit has passed).
    public var busySince: Date?
    /// A command's answer has not come, also past its time limit (CommandRunner.awaitingReply).
    public var awaitingReply: Bool
    public var now: Date
    /// The language, the formatting locale and the calendar.
    public var text: MenuText

    public init(state: HelperState?, link: LinkView, isDemo: Bool = false, noticeUnread: Bool = false,
                noticeAt: Date? = nil, limitEndedAt: Date? = nil, busySince: Date? = nil, awaitingReply: Bool = false,
                now: Date, text: MenuText) {
        self.state = state
        self.link = link
        self.isDemo = isDemo
        self.noticeUnread = noticeUnread
        self.noticeAt = noticeAt
        self.limitEndedAt = limitEndedAt
        self.busySince = busySince
        self.awaitingReply = awaitingReply
        self.now = now
        self.text = text
    }

    /// Quitting turns Stay Awake off first: it is on, or a command that may turn it on has not been answered.
    /// The quit item's subtitle and the app's quit both read this.
    public var endsModeOnQuit: Bool { state?.mode == .noSleep || busySince != nil || awaitingReply }
}

/// What a menu item does; the app's MenuController routes it. "Quit Doppio" has none: it is AppKit's
/// terminate:, which every other way of quitting goes through as well.
public enum MenuCommand: Equatable, Sendable {
    case start(TimeInterval?)
    case stop
    case setLimit(TimeInterval)
    case extendLimit
    case removeLimit
    case dismissNotice
    case restoreForeignFlag
    case copyRecoveryCommand
    case showLimitWindow
    case showRecoveryGuide
}

/// The menu bar icon: the cup's mode, a mark in its corner and the dimming while connecting.
public struct IconState: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case normal, awake }
    public enum Badge: Equatable, Sendable {
        case none
        /// A dot: an unread notice.
        case notice
        /// A "!": a problem that needs action.
        case alert
    }

    public var mode: Mode
    public var badge: Badge
    public var connecting: Bool
}

/// The status header, the menu's first item.
public struct Header: Equatable, Sendable {
    public enum Glyph: Equatable, Sendable { case normal, awake, unknown, connecting }

    public struct Row: Equatable, Sendable {
        public enum Style: Equatable, Sendable {
            /// An orange symbol and a medium title in the label colour.
            case warning
            /// Secondary symbol and title.
            case info
        }

        /// An SF Symbol name.
        public var symbol: String
        public var style: Style
        public var title: String
        public var detail: String?
        /// A progress indicator instead of the symbol (a static one with Reduce Motion).
        public var spinner = false
    }

    public var glyph: Glyph
    public var title: String
    public var lines: [String]
    public var rows: [Row]
    /// The whole header as VoiceOver reads it: one text.
    public var spoken: String
}

/// One menu item as the content wants it.
public struct MenuItemContent: Equatable, Sendable {
    public enum Image: Equatable, Sendable {
        case symbol(String)
        /// StatusIcon.menuImage(.start): the steaming cup.
        case startCup
        /// StatusIcon.menuImage(.stop): the empty cup.
        case stopCup
    }

    public var title: String
    public var subtitle: String?
    public var badge: String?
    /// Nil: no image of our own (terminate: gets AppKit's automatic Quit symbol).
    public var image: Image?
    public var enabled = true
    public var hidden = false
    public var checked = false
    /// When VoiceOver should say more than the title (the effect of a preset).
    public var accessibilityLabel: String?
    /// Nil: the item does nothing of its own (a submenu parent, the limit already chosen, or "Quit Doppio",
    /// whose action is terminate:).
    public var command: MenuCommand?
}

/// The submenu of "Turn On with Time Limit" / "Change Time Limit". Its items exist in every state; the content
/// hides some.
public struct LimitSubmenu: Equatable, Sendable {
    /// The checkmark column, only where "No Time Limit" can be checked.
    public var showsStateColumn: Bool
    public var extend: MenuItemContent
    public var noLimit: MenuItemContent
    public var presets: [MenuItemContent]
    public var custom: MenuItemContent

    public var topSeparatorHidden: Bool { extend.hidden && noLimit.hidden }
}

/// Everything the status item and its menu show, as a pure function of MenuInput (`make`).
public struct MenuContent: Equatable, Sendable {
    public var icon: IconState
    /// The status item's tooltip.
    public var statusDescription: String
    /// The status item's VoiceOver label: the description in the language's spoken forms.
    public var statusAccessibilityLabel: String
    public var header: Header
    public var restoreSleep: MenuItemContent
    public var copyCommand: MenuItemContent
    public var hideNotice: MenuItemContent
    /// "Turn On Stay Awake" or "Turn Off Stay Awake": one item whose title, image and command change.
    public var mode: MenuItemContent
    /// "Turn On with Time Limit" or "Change Time Limit": one submenu parent.
    public var limit: MenuItemContent
    public var submenu: LimitSubmenu
    public var recoveryGuide: MenuItemContent
    public var quit: MenuItemContent

    public var problemSeparatorHidden: Bool { restoreSleep.hidden && copyCommand.hidden && hideNotice.hidden }

    /// How long a "Time limit ended at …" row stays.
    public static let limitEndedShownFor: TimeInterval = 12 * 3600

    public static func make(_ input: MenuInput) -> MenuContent {
        Builder(input).build()
    }
}

/// One `make` call.
private struct Builder {
    enum Situation {
        case connecting
        case linkProblem(LinkProblem)
        case known(HelperState)
    }

    /// A header row and what VoiceOver says for it.
    struct SpokenRow {
        var row: Header.Row
        var spoken: [String]
    }

    let input: MenuInput
    let situation: Situation
    let state: HelperState?
    let busy: Bool
    /// What blocks turning Stay Awake on, and what ended it: only while it is off.
    let blocker: HelperState.EnableBlocker?
    let notice: HelperState.Notice?

    init(_ input: MenuInput) {
        self.input = input
        switch input.link {
        case .connecting: situation = .connecting
        case .problem(let problem): situation = .linkProblem(problem)
        // Ready, but the first state is still on its way.
        case .ready: situation = input.state.map(Situation.known) ?? .connecting
        }
        if case .known(let state) = situation { self.state = state } else { state = nil }
        busy = input.busySince != nil
        let normal = state?.mode == .normal
        blocker = normal ? state?.enableBlocker : nil
        notice = normal ? state?.notice : nil
    }

    var now: Date { input.now }
    var text: MenuText { input.text }
    var words: any Words { input.text.words }
    var noSleep: Bool { state?.mode == .noSleep }

    func until(_ end: Date) -> String { text.until(end, now: now) }
    func spokenUntil(_ end: Date) -> String { text.spokenUntil(end, now: now) }
    func said(_ shown: String) -> Phrase { text.said(shown) }

    func build() -> MenuContent {
        let header = makeHeader()
        let canStart = state.map { $0.mode == .normal && $0.enableBlocker == nil } == true && !busy
        let mode = noSleep
            ? MenuItemContent(title: words.stop, image: .stopCup, enabled: !busy, command: .stop)
            : MenuItemContent(title: words.start, image: .startCup, enabled: canStart, command: .start(nil))
        // A submenu opens even when its items are disabled (HIG), so its parent is always enabled.
        let limit = MenuItemContent(title: noSleep ? words.changeLimit : words.startWithLimit, image: .symbol("timer"))
        let linkProblem: Bool = { if case .linkProblem = situation { return true } else { return false } }()
        let status = status()
        return MenuContent(
            icon: icon(),
            statusDescription: words.statusDescription(status.shown, demo: input.isDemo),
            statusAccessibilityLabel: words.statusDescription(status.spoken, demo: input.isDemo),
            header: header,
            restoreSleep: MenuItemContent(title: words.restoreSleep, image: .symbol("moon.zzz"), enabled: !busy,
                                          hidden: !(state?.mode == .normal && state?.foreignFlag == true),
                                          command: .restoreForeignFlag),
            copyCommand: MenuItemContent(title: words.copyCommand, subtitle: MenuText.recoveryCommand,
                                         image: .symbol("doc.on.doc"),
                                         hidden: !(linkProblem || state?.flagControlOK == false),
                                         command: .copyRecoveryCommand),
            hideNotice: MenuItemContent(title: words.hideNotice, image: .symbol("eye.slash"), enabled: !busy,
                                        hidden: notice == nil, command: .dismissNotice),
            mode: mode,
            limit: limit,
            submenu: submenu(canStart: canStart),
            recoveryGuide: MenuItemContent(title: words.recoveryGuide, image: .symbol("lifepreserver"),
                                           command: .showRecoveryGuide),
            quit: MenuItemContent(title: words.quit, subtitle: input.endsModeOnQuit ? words.quitEndsMode : nil))
    }

    // MARK: Icon and status (the first matching rule wins)

    func icon() -> IconState {
        switch situation {
        case .connecting:
            return IconState(mode: .normal, badge: .none, connecting: true)
        case .linkProblem:
            // The mode is unknown: the bar never claims Stay Awake then.
            return IconState(mode: .normal, badge: .alert, connecting: false)
        case .known(let state):
            let mode: IconState.Mode = state.mode == .noSleep ? .awake : .normal
            if needsAction(state) { return IconState(mode: mode, badge: .alert, connecting: false) }
            return IconState(mode: mode, badge: input.noticeUnread && notice != nil ? .notice : .none, connecting: false)
        }
    }

    func needsAction(_ state: HelperState) -> Bool {
        (state.mode == .normal && state.foreignFlag) || !state.flagControlOK || blocker == .cannotSaveState
    }

    /// The status after "Doppio – ", as the tooltip shows it and as VoiceOver says it.
    func status() -> Phrase {
        switch situation {
        case .connecting:
            return Phrase(words.statusConnecting)
        case .linkProblem(let problem):
            return Phrase(words.status(problem))
        case .known(let state):
            if state.mode == .normal && state.foreignFlag { return Phrase(words.statusForeignFlag) }
            if !state.flagControlOK { return Phrase(words.statusNoControl) }
            if blocker == .cannotSaveState { return Phrase(words.statusSaveError) }
            if state.mode == .noSleep {
                return state.deadline.map { words.statusOnUntil(text.end($0, now: now)) } ?? words.statusOnNoLimit
            }
            if let notice {
                let reason = text.noticeReason(notice)
                return input.noticeAt.map { words.statusEndedAt(text.time($0), reason: reason) }
                    ?? words.statusEnded(reason: reason)
            }
            return Phrase(words.statusOff)
        }
    }

    // MARK: Header

    func makeHeader() -> Header {
        var glyph = Header.Glyph.normal
        var title: Phrase
        var lines: [Phrase] = []
        var rows: [SpokenRow] = []

        switch situation {
        case .connecting:
            glyph = .connecting
            title = said(words.connectingTitle)
            lines = [said(words.lidUnknownYet)]
        case .linkProblem(let problem):
            glyph = .unknown
            title = said(words.title(problem))
            lines = [said(words.lidUnknown)]
            if problem == .otherVersion { lines.append(said(words.reinstall)) }
            lines.append(said(words.pointToGuide))
            if problem == .notRunning {
                rows.append(row("arrow.clockwise", .info, said(words.reconnecting), spinner: true))
            } else if problem == .notResponding {
                rows.append(row("hourglass", .info, said(words.waitingForAnswer), spinner: true))
            }
        case .known(let state):
            let lid = !state.flagControlOK ? words.lidUnknown
                : (state.mode == .noSleep || state.foreignFlag ? words.lidAwake : words.lidSleeps)
            if !state.flagControlOK {
                rows.append(row("exclamationmark.triangle.fill", .warning, said(words.noControlTitle),
                                said(words.noControlDetail)))
            }
            if state.mode == .noSleep {
                glyph = .awake
                if let deadline = state.deadline {
                    title = words.untilTitle(text.end(deadline, now: now))
                    lines = [words.timeLeft(text.countdown(deadline.timeIntervalSince(now)))]
                } else {
                    title = words.noLimitTitle
                }
                lines.append(said(lid))
                rows += awakeRows(state)
            } else {
                title = said(state.foreignFlag ? words.foreignTitle : words.normalTitle)
                lines = [said(lid)]
                rows += normalRows(state)
            }
        }
        // Rows that come and go sit at the bottom, so the rows above them do not move.
        if let since = input.busySince, now.timeIntervalSince(since) >= 1 {
            rows.append(row("hourglass", .info, said(words.waitingForHelper), spinner: true))
        }
        if input.isDemo {
            rows.append(row("info.circle", .info, said(words.demo)))
        }

        let spoken = [title.spoken] + lines.map(\.spoken) + rows.flatMap(\.spoken)
        return Header(glyph: glyph, title: title.shown, lines: lines.map(\.shown), rows: rows.map(\.row),
                      spoken: MenuText.sentences(spoken))
    }

    func row(_ symbol: String, _ style: Header.Row.Style, _ title: Phrase, _ detail: Phrase? = nil,
             spinner: Bool = false) -> SpokenRow {
        SpokenRow(row: Header.Row(symbol: symbol, style: style, title: title.shown, detail: detail?.shown, spinner: spinner),
                  spoken: [title.spoken] + (detail.map { [$0.spoken] } ?? []))
    }

    /// Stay Awake on: temperature, then the battery (or the warning that it ends Stay Awake before the limit).
    func awakeRows(_ state: HelperState) -> [SpokenRow] {
        let p = state.power
        var rows: [SpokenRow] = []
        if p.thermalLevel >= GuardLimits.thermalHeavy || (p.batteryTemperatureC ?? 0) >= MenuText.warmBatteryC {
            rows.append(row("thermometer.high", .warning, said(words.heatTitle), said(words.heatDetail)))
        }
        if let deadline = state.deadline, let pct = p.batteryPercent,
           let cutoff = MenuText.batteryCutoff(p, now: now), cutoff < deadline.addingTimeInterval(-600) {
            let title = cutoff <= now.addingTimeInterval(300)
                ? words.batteryEndsModeSoon
                : words.batteryEndsModeAt(text.time(cutoff))
            rows.append(row("exclamationmark.triangle.fill", .warning, said(title), said(words.plugIn(pct))))
        } else if let row = batteryRow(p, guarded: true) {
            rows.append(row)
        }
        return rows
    }

    /// Stay Awake off: the notice or the expired limit, what blocks turning it on, and the battery unless a
    /// warning took its place.
    func normalRows(_ state: HelperState) -> [SpokenRow] {
        var rows: [SpokenRow] = []
        var warned = !state.flagControlOK
        if let notice {
            let remedy = text.noticeRemedy(notice, whileBlockedBy: blocker)
            rows.append(row(notice.isWarning ? "exclamationmark.triangle.fill" : "info.circle",
                            notice.isWarning ? .warning : .info, noticeTitle(notice), remedy.map(said)))
            warned = warned || notice.isWarning
            if remedy == nil, let row = blockerRow() {
                rows.append(row)
                warned = true
            }
        } else {
            if let ended = input.limitEndedAt, now.timeIntervalSince(ended) <= MenuContent.limitEndedShownFor {
                rows.append(row("info.circle", .info, said(words.limitEnded(text.time(ended)))))
            }
            if let row = blockerRow() {
                rows.append(row)
                warned = true
            }
        }
        if !warned, let row = batteryRow(state.power, guarded: false) { rows.append(row) }
        return rows
    }

    func blockerRow() -> SpokenRow? {
        guard let blocker, let words = text.blockerRow(blocker) else { return nil }
        return row("exclamationmark.triangle.fill", .warning, words.title, words.detail)
    }

    /// "Battery 82%" (on the adapter "Power adapter · battery 100%"); none on a Mac without a battery. With Stay
    /// Awake on battery the detail says where the guard ends it.
    func batteryRow(_ p: PowerSnapshot, guarded: Bool) -> SpokenRow? {
        guard let pct = p.batteryPercent else { return nil }
        guard p.onBattery else {
            return row("battery.100percent.bolt", .info, words.adapter(pct))
        }
        let quarter = min(4, max(1, (pct + 12) / 25)) * 25
        return row("battery.\(quarter)percent", .info, said(words.battery(pct)),
                   guarded ? said(words.guardLine(minPercent: GuardLimits.minPercent)) : nil)
    }

    func noticeTitle(_ notice: HelperState.Notice) -> Phrase {
        let reason = text.noticeReason(notice)
        return input.noticeAt.map { words.noticeRowAt(text.time($0), reason: reason) } ?? words.noticeRow(reason: reason)
    }

    // MARK: Submenu

    func submenu(canStart: Bool) -> LimitSubmenu {
        let deadline = noSleep ? state?.deadline : nil
        var extend = MenuItemContent(title: words.extend, hidden: deadline == nil, command: .extendLimit)
        if let deadline {
            let end = MenuText.extendedEnd(deadline: deadline)
            extend.badge = until(end)
            extend.accessibilityLabel = words.extendLabel(until: spokenUntil(end))
            extend.enabled = !busy
        }
        let unlimited = noSleep && deadline == nil
        let noLimit = MenuItemContent(title: words.noLimit, enabled: !busy, hidden: !noSleep, checked: unlimited,
                                      command: unlimited ? nil : .removeLimit)
        let presets = MenuText.presetHours.map { hours -> MenuItemContent in
            let duration = TimeInterval(hours * 3600)
            let end = now.addingTimeInterval(duration)
            return MenuItemContent(
                title: words.preset(hours: hours), badge: until(end), enabled: noSleep ? !busy : canStart,
                accessibilityLabel: noSleep ? words.changeLabel(hours: hours, until: spokenUntil(end))
                                            : words.startLabel(hours: hours, until: spokenUntil(end)),
                command: noSleep ? .setLimit(duration) : .start(duration))
        }
        return LimitSubmenu(showsStateColumn: unlimited, extend: extend, noLimit: noLimit, presets: presets,
                            custom: MenuItemContent(title: words.customTime, enabled: noSleep ? !busy : canStart,
                                                    command: .showLimitWindow))
    }
}
