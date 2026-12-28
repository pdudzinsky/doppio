import DoppioCore
import Foundation

/// The language of every text the app shows or says: English is the base, Polish the translation. The app reads
/// it once at launch (`init(preferredLocalizations:)`) and passes it on in a MenuText; nothing keeps a language of
/// its own.
public enum Language: String, CaseIterable, Sendable {
    case en
    case pl

    /// Polish when the bundle's first preferred localization is Polish; English for every other language.
    public init(preferredLocalizations: [String]) {
        let first = preferredLocalizations.first.flatMap { Locale.Language(identifier: $0).languageCode?.identifier }
        self = first == "pl" ? .pl : .en
    }

    /// This language's table.
    var words: any Words {
        switch self {
        case .en: English()
        case .pl: Polish()
        }
    }
}

/// A text as the screen shows it and as VoiceOver says it.
struct Phrase: Equatable, Sendable {
    var shown: String
    var spoken: String

    init(_ shown: String, spoken: String) {
        self.shown = shown
        self.spoken = spoken
    }

    /// Said as shown.
    init(_ text: String) {
        self.init(text, spoken: text)
    }
}

/// One language's wording of every text: the status item, the menu, the header, the time window, the recovery
/// window, the hidden main menu, the alerts and the announcements. English and Polish each implement every
/// requirement (there are no defaults), so a text missing in either language does not compile. The rules that
/// pick a text (which code gets which row, remedy or alert) are MenuText's and the same for every language.
///
/// A Phrase is a text whose VoiceOver form is the language's own; every other text in the header is spoken as
/// `spoken(_:)` makes it, and in the status item as it is shown.
protocol Words: Sendable {
    // MARK: Numbers, durations and spoken forms

    /// "82%" / "82 %" (NBSP).
    func percent(_ value: Int) -> String
    /// The language-only locale of durations ("3 hr 42 min" / "3 godz. 42 min").
    var durationLocale: Locale { get }
    /// How VoiceOver says a header text that has no spoken form of its own.
    func spoken(_ shown: String) -> String

    // MARK: Status item: the tooltip, and the VoiceOver label built from the spoken status

    func statusDescription(_ status: String, demo: Bool) -> String
    var statusOff: String { get }
    var statusOnNoLimit: Phrase { get }
    func statusOnUntil(_ until: Phrase) -> Phrase
    func statusEndedAt(_ time: String, reason: Phrase) -> Phrase
    /// The arrival time is unknown.
    func statusEnded(reason: Phrase) -> Phrase
    var statusConnecting: String { get }
    var statusForeignFlag: String { get }
    var statusNoControl: String { get }
    var statusSaveError: String { get }
    func status(_ problem: LinkProblem) -> String

    // MARK: Menu items

    var start: String { get }
    var stop: String { get }
    var startWithLimit: String { get }
    var changeLimit: String { get }
    var restoreSleep: String { get }
    var copyCommand: String { get }
    var hideNotice: String { get }
    var recoveryGuide: String { get }
    var quit: String { get }
    var quitEndsMode: String { get }
    var extend: String { get }
    var noLimit: String { get }
    var customTime: String { get }
    func preset(hours: Int) -> String
    /// VoiceOver labels of the presets and of the extension; `until` is the spoken end.
    func startLabel(hours: Int, until: String) -> String
    func changeLabel(hours: Int, until: String) -> String
    func extendLabel(until: String) -> String

    // MARK: Ends

    func untilToday(_ time: String) -> String
    func untilTomorrow(_ time: String) -> String
    func untilLater(_ end: Date, time: String, _ formats: Formats) -> String
    func spokenUntilLater(_ end: Date, time: String, _ formats: Formats) -> String

    // MARK: Header: titles and lines

    var connectingTitle: String { get }
    var normalTitle: String { get }
    var foreignTitle: String { get }
    var noLimitTitle: Phrase { get }
    func untilTitle(_ until: Phrase) -> Phrase
    func title(_ problem: LinkProblem) -> String
    var lidSleeps: String { get }
    var lidAwake: String { get }
    var lidUnknown: String { get }
    var lidUnknownYet: String { get }
    var pointToGuide: String { get }
    var reinstall: String { get }
    func timeLeft(_ countdown: Phrase) -> Phrase

    // MARK: Header: rows

    var reconnecting: String { get }
    var waitingForAnswer: String { get }
    var waitingForHelper: String { get }
    var demo: String { get }
    var noControlTitle: String { get }
    var noControlDetail: String { get }
    var heatTitle: String { get }
    var heatDetail: String { get }
    func guardLine(minPercent: Int) -> String
    func battery(_ percent: Int) -> String
    func adapter(_ percent: Int) -> Phrase
    func batteryEndsModeAt(_ time: String) -> String
    var batteryEndsModeSoon: String { get }
    func plugIn(_ percent: Int) -> String
    func limitEnded(_ time: String) -> String
    func noticeRowAt(_ time: String, reason: Phrase) -> Phrase
    func noticeRow(reason: Phrase) -> Phrase
    var noticeRemedyBattery: String { get }
    var noticeRemedyHeat: String { get }
    var noticeRemedyBatteryHeat: String { get }

    // MARK: What ended Stay Awake (the reason after "Ended: ")

    func reasonBatteryAt(_ percent: Int) -> String
    func reasonLowTime(minutes: Int) -> Phrase
    var reasonBatteryCritical: String { get }
    var reasonBatteryTooHot: String { get }
    var reasonMacTooHot: String { get }
    var reasonHelperCrashed: String { get }
    var reasonRestarted: String { get }
    var reasonHelperStopped: String { get }
    var reasonAppGone: String { get }
    var reasonRestoredByAnotherApp: String { get }
    var reasonUnknown: String { get }

    // MARK: What blocks Stay Awake: header rows, alert sentences and remedies

    func blockerLowBattery(_ percent: Int, needs required: Int) -> String
    var blockerMacTooHot: String { get }
    var blockerBatteryTooHot: String { get }
    var blockerBatteryCritical: String { get }
    func blockerLowTime(minutes: Int) -> Phrase
    var blockerSaveError: String { get }
    var blockerNoControl: String { get }
    /// A blocker this build cannot read.
    var blockerUnavailable: String { get }
    func sentenceLowBattery(_ percent: Int, needs required: Int) -> String
    func sentenceUnavailable(reason: String) -> String
    var sentenceForeignFlag: String { get }
    var sentenceSaveError: String { get }
    var sentenceNoControl: String { get }
    var remedyPlugInOrCharge: String { get }
    var remedyWaitToCool: String { get }
    var remedyPlugIn: String { get }
    var remedyMacCool: String { get }
    var remedyBatteryCool: String { get }
    var remedyChooseRestoreSleep: String { get }

    // MARK: The time window

    var commitStart: String { get }
    var commitChange: String { get }
    /// The dial's VoiceOver label.
    var limitWindowFieldLabel: String { get }
    var cancel: String { get }
    func currentUntil(_ until: String) -> String
    var currentNoLimit: String { get }
    /// What VoiceOver says after the dial's end time: the day and the countdown.
    func previewToday(_ countdown: Phrase) -> Phrase
    func previewTomorrow(_ countdown: Phrase) -> Phrase
    /// The dial's centre: the day above the end time (upper-cased there) and the countdown under it.
    var dialToday: String { get }
    var dialTomorrow: String { get }
    func dialCountdown(_ countdown: Phrase) -> Phrase
    /// The dial's tooltip and VoiceOver help: how to set the time.
    var dialHelp: String { get }

    // MARK: The recovery window

    func guideMissing(command: String) -> String
    /// The label above the guide's sections after the first aid.
    var otherSituations: String { get }
    /// The button beside the first aid's first step: it opens Terminal and nothing else.
    var openTerminal: String { get }
    /// A copy button for a moment after its click (before it, the button says `copy`).
    var copied: String { get }
    /// A copy button's VoiceOver label: the command it copies.
    func copyCommandLabel(_ command: String) -> String

    // MARK: The hidden main menu

    var fileMenu: String { get }
    var editMenu: String { get }
    var close: String { get }
    var copy: String { get }
    var selectAll: String { get }

    // MARK: Alerts

    var ok: String { get }
    var seeGuide: String { get }
    var noAnswer: String { get }
    var conflict: String { get }
    var refusedWithoutReason: String { get }
    var notInNormalMode: String { get }
    var restoreFailed: String { get }
    func limitTooShort(minutes: Int) -> String
    func alertTitle(_ kind: CommandKind) -> String

    // MARK: Announcements (VoiceOver); `until` is the spoken end

    func announceEnabled(until: String) -> String
    var announceEnabledNoLimit: String { get }
    func announceLimit(until: String) -> String
    var announceNoLimit: String { get }
    var announceDisabled: String { get }
    var announceNoticeCleared: String { get }
    var announceSleepRestored: String { get }
    /// The recovery command copied (the menu's "Copy Recovery Command", the guide's first copy button).
    var announceCopied: String { get }
    /// Any other command of the guide copied.
    var announceCommandCopied: String { get }
    func announceNotice(reason: Phrase) -> String
}
