import DoppioCore
import Foundation

/// The base language. Stay Awake names the no-sleep mode; the owner turns it on and off, and anything else ends
/// it. VoiceOver says every text as shown unless the text has a spoken form of its own (a Phrase): English never
/// rewrites what it shows.
struct English: Words {
    static let nbsp = "\u{00A0}"

    /// The English plural of a count: one for 1, other otherwise.
    static func plural(_ n: Int, one: String, other: String) -> String {
        n == 1 ? one : other
    }

    // MARK: Numbers, durations and spoken forms

    /// No space, whatever the region: en_DE's percent style would write "82 %".
    func percent(_ value: Int) -> String { "\(value)%" }
    /// "3 hr 42 min" in every English region (en_GB would write "3 hrs 42 min").
    var durationLocale: Locale { Locale(identifier: "en") }
    func spoken(_ shown: String) -> String { shown }

    // MARK: Status item

    func statusDescription(_ status: String, demo: Bool) -> String { "\(demo ? "Doppio (demo)" : "Doppio") – \(status)" }
    var statusOff: String { "Stay Awake is off" }
    var statusOnNoLimit: Phrase { Phrase("Stay Awake, no time limit", spoken: "Stay Awake is on, no time limit") }
    func statusOnUntil(_ until: Phrase) -> Phrase { Phrase("Stay Awake \(until.shown)", spoken: "Stay Awake is on \(until.spoken)") }
    func statusEndedAt(_ time: String, reason: Phrase) -> Phrase {
        Phrase("Stay Awake ended at \(time): \(reason.shown)", spoken: "Stay Awake ended at \(time): \(reason.spoken)")
    }
    func statusEnded(reason: Phrase) -> Phrase {
        Phrase("Stay Awake ended: \(reason.shown)", spoken: "Stay Awake ended: \(reason.spoken)")
    }
    var statusConnecting: String { "connecting to the helper" }
    var statusForeignFlag: String { "another app turned off sleep" }
    var statusNoControl: String { "can’t control sleep" }
    var statusSaveError: String { "helper can’t save its state" }

    func status(_ problem: LinkProblem) -> String {
        switch problem {
        case .notRunning: "helper isn’t running"
        case .notResponding: "helper isn’t responding"
        case .otherVersion: "helper version doesn’t match"
        case .unreadable: "unreadable response from the helper"
        }
    }

    // MARK: Menu items

    var start: String { "Turn On Stay Awake" }
    var stop: String { "Turn Off Stay Awake" }
    var startWithLimit: String { "Turn On with Time Limit" }
    var changeLimit: String { "Change Time Limit" }
    var restoreSleep: String { "Restore Sleep" }
    var copyCommand: String { "Copy Recovery Command" }
    var hideNotice: String { "Clear Notice" }
    var recoveryGuide: String { "Recovery Guide" }
    var quit: String { "Quit Doppio" }
    var quitEndsMode: String { "Also turns off Stay Awake" }
    var extend: String { "Extend by 1 Hour" }
    var noLimit: String { "No Time Limit" }
    var customTime: String { "Until a Specific Time…" }
    func preset(hours: Int) -> String { Self.plural(hours, one: "For 1 Hour", other: "For \(hours) Hours") }
    func startLabel(hours: Int, until: String) -> String {
        Self.plural(hours, one: "Turn on Stay Awake for 1 hour, \(until)", other: "Turn on Stay Awake for \(hours) hours, \(until)")
    }
    func changeLabel(hours: Int, until: String) -> String {
        Self.plural(hours, one: "Change time limit to 1 hour, \(until)", other: "Change time limit to \(hours) hours, \(until)")
    }
    func extendLabel(until: String) -> String { "Extend by 1 hour, \(until)" }

    // MARK: Ends: "until 6:50 PM", "until 10:48 AM tomorrow", "until Thu, Dec 17 at 9:05 AM";
    // spoken "until Thursday, December 17 at 9:05 AM"

    func untilToday(_ time: String) -> String { "until \(time)" }
    func untilTomorrow(_ time: String) -> String { "until \(time) tomorrow" }
    func untilLater(_ end: Date, time: String, _ formats: Formats) -> String {
        "until \(formats.template("EEEMMMd", end)) at \(time)"
    }
    func spokenUntilLater(_ end: Date, time: String, _ formats: Formats) -> String {
        "until \(formats.template("EEEE", end)), \(formats.template("MMMMd", end)) at \(time)"
    }

    // MARK: Header: titles and lines

    var connectingTitle: String { "Connecting to the helper…" }
    var normalTitle: String { "Stay Awake is off" }
    var foreignTitle: String { "Another app turned off sleep" }
    var noLimitTitle: Phrase { Phrase("Stay Awake, no time limit", spoken: "Stay Awake is on, no time limit") }
    func untilTitle(_ until: Phrase) -> Phrase { Phrase("Stay Awake \(until.shown)", spoken: "Stay Awake is on \(until.spoken)") }

    func title(_ problem: LinkProblem) -> String {
        switch problem {
        case .notRunning: "Doppio helper isn’t running"
        case .notResponding: "Doppio helper isn’t responding"
        case .otherVersion: "Doppio helper version doesn’t match"
        case .unreadable: "Unreadable response from the helper"
        }
    }

    var lidSleeps: String { "Your Mac sleeps when you close the lid." }
    var lidAwake: String { "Your Mac stays awake with the lid closed." }
    var lidUnknown: String { "Your Mac might not sleep." }
    var lidUnknownYet: String { "Checking whether your Mac will sleep…" }
    var pointToGuide: String { "Choose Recovery Guide below." }
    var reinstall: String { "Reinstall Doppio." }
    func timeLeft(_ countdown: Phrase) -> Phrase { Phrase("\(countdown.shown) remaining", spoken: "\(countdown.spoken) remaining") }

    // MARK: Header: rows

    var reconnecting: String { "Reconnecting…" }
    var waitingForAnswer: String { "Waiting for a response…" }
    var waitingForHelper: String { "Waiting for the helper…" }
    var demo: String { "Demo mode: no changes to your Mac." }
    var noControlTitle: String { "Doppio can’t control sleep" }
    var noControlDetail: String { "Sleep might stay off. Use the recovery command." }
    var heatTitle: String { "Your Mac is getting hot" }
    var heatDetail: String { "If it gets hotter, Stay Awake ends." }
    func guardLine(minPercent: Int) -> String { "Stay Awake ends below \(percent(minPercent))." }
    func battery(_ percent: Int) -> String { "Battery \(self.percent(percent))" }
    func adapter(_ percent: Int) -> Phrase {
        Phrase("Power adapter · battery \(self.percent(percent))", spoken: "Power adapter, battery \(self.percent(percent))")
    }
    func batteryEndsModeAt(_ time: String) -> String { "Battery ends Stay Awake around \(time)" }
    var batteryEndsModeSoon: String { "Battery ends Stay Awake soon" }
    func plugIn(_ percent: Int) -> String { "Battery \(self.percent(percent)). Connect to power." }
    func limitEnded(_ time: String) -> String { "Time limit ended at \(time)" }
    func noticeRowAt(_ time: String, reason: Phrase) -> Phrase {
        Phrase("Ended at \(time): \(reason.shown)", spoken: "Ended at \(time): \(reason.spoken)")
    }
    func noticeRow(reason: Phrase) -> Phrase { Phrase("Ended: \(reason.shown)", spoken: "Ended: \(reason.spoken)") }
    var noticeRemedyBattery: String { "Connect to power to turn Stay Awake back on." }
    var noticeRemedyHeat: String { "Let your Mac cool down to turn Stay Awake back on." }
    var noticeRemedyBatteryHeat: String { "Let the battery cool down to turn Stay Awake back on." }

    // MARK: What ended Stay Awake: tense-neutral fragments, NBSPs inside ("at 19%", "30 min")

    func reasonBatteryAt(_ percent: Int) -> String { "battery at\(Self.nbsp)\(self.percent(percent))" }
    func reasonLowTime(minutes: Int) -> Phrase {
        Phrase("less than \(minutes)\(Self.nbsp)min of battery remaining",
               spoken: Self.plural(minutes, one: "less than 1 minute of battery remaining",
                                   other: "less than \(minutes) minutes of battery remaining"))
    }
    var reasonBatteryCritical: String { "battery critically low" }
    var reasonBatteryTooHot: String { "battery too hot" }
    var reasonMacTooHot: String { "Mac too hot" }
    var reasonHelperCrashed: String { "helper quit unexpectedly" }
    var reasonRestarted: String { "Mac restarted" }
    var reasonHelperStopped: String { "helper stopped" }
    var reasonAppGone: String { "Doppio stopped running" }
    var reasonRestoredByAnotherApp: String { "another app restored sleep" }
    var reasonUnknown: String { "reason unknown" }

    // MARK: What blocks Stay Awake

    func blockerLowBattery(_ percent: Int, needs required: Int) -> String {
        "Battery \(self.percent(percent)): Stay Awake needs \(self.percent(required))"
    }
    var blockerMacTooHot: String { "Your Mac is too hot" }
    var blockerBatteryTooHot: String { "The battery is too hot" }
    var blockerBatteryCritical: String { "The battery is critically low" }
    func blockerLowTime(minutes: Int) -> Phrase {
        Phrase("Less than \(minutes)\(Self.nbsp)min of battery remaining",
               spoken: Self.plural(minutes, one: "Less than 1 minute of battery remaining",
                                   other: "Less than \(minutes) minutes of battery remaining"))
    }
    var blockerSaveError: String { "Doppio helper can’t save its state" }
    var blockerNoControl: String { "Doppio can’t control sleep" }
    var blockerUnavailable: String { "Stay Awake isn’t available" }
    func sentenceLowBattery(_ percent: Int, needs required: Int) -> String {
        "The battery is at \(self.percent(percent)). Stay Awake needs at least \(self.percent(required))."
    }
    func sentenceUnavailable(reason: String) -> String { "Stay Awake isn’t available: \(reason)." }
    var sentenceForeignFlag: String { "Another app turned off sleep." }
    var sentenceSaveError: String { "Doppio helper can’t save its state." }
    var sentenceNoControl: String { "Doppio can’t control sleep." }
    var remedyPlugInOrCharge: String { "Connect to power or charge the battery." }
    var remedyWaitToCool: String { "Let it cool down." }
    var remedyPlugIn: String { "Connect to power." }
    var remedyMacCool: String { "Let your Mac cool down." }
    var remedyBatteryCool: String { "Let the battery cool down." }
    var remedyChooseRestoreSleep: String { "Choose Restore Sleep in the Doppio menu." }

    // MARK: The time window

    var commitStart: String { "Turn On" }
    var commitChange: String { "Change" }
    var limitWindowFieldLabel: String { "End time" }
    var cancel: String { "Cancel" }
    func currentUntil(_ until: String) -> String { "Currently \(until)" }
    var currentNoLimit: String { "Currently no time limit" }
    func previewToday(_ countdown: Phrase) -> Phrase {
        Phrase("Today, in \(countdown.shown)", spoken: "Today, in \(countdown.spoken)")
    }
    func previewTomorrow(_ countdown: Phrase) -> Phrase {
        Phrase("Tomorrow, in \(countdown.shown)", spoken: "Tomorrow, in \(countdown.spoken)")
    }
    var dialToday: String { "Today" }
    var dialTomorrow: String { "Tomorrow" }
    func dialCountdown(_ countdown: Phrase) -> Phrase { Phrase("in \(countdown.shown)", spoken: "in \(countdown.spoken)") }
    var dialHelp: String {
        "Drag the handle, scroll, or type a time. The arrow keys change it by 5\(Self.nbsp)minutes, or by 1\(Self.nbsp)hour with Shift."
    }

    // MARK: The recovery window

    func guideMissing(command: String) -> String {
        "The Recovery Guide is missing from the app. To restore sleep, run this in Terminal: \(command)"
    }
    var otherSituations: String { "Other situations" }
    var openTerminal: String { "Open Terminal" }
    var copied: String { "Copied" }
    func copyCommandLabel(_ command: String) -> String { "Copy command: \(command)" }

    // MARK: The hidden main menu

    var fileMenu: String { "File" }
    var editMenu: String { "Edit" }
    var close: String { "Close" }
    var copy: String { "Copy" }
    var selectAll: String { "Select All" }

    // MARK: Alerts

    var ok: String { "OK" }
    var seeGuide: String { "See the Recovery Guide." }
    var noAnswer: String { "Doppio helper isn’t responding." }
    var conflict: String { "The status changed at the same moment. Try again." }
    var refusedWithoutReason: String { "Doppio helper refused the request." }
    var notInNormalMode: String { "Turn off Stay Awake first." }
    var restoreFailed: String { "Sleep might still be off." }
    func limitTooShort(minutes: Int) -> String {
        Self.plural(minutes, one: "Choose a time limit of at least 1 minute.",
                    other: "Choose a time limit of at least \(minutes) minutes.")
    }

    func alertTitle(_ kind: CommandKind) -> String {
        switch kind {
        case .enable: "Can’t Turn On Stay Awake"
        case .changeLimit: "Can’t Change Time Limit"
        case .disable: "Can’t Turn Off Stay Awake"
        case .dismissNotice: "Can’t Clear Notice"
        case .restoreForeignFlag: "Can’t Restore Sleep"
        }
    }

    // MARK: Announcements

    func announceEnabled(until: String) -> String { "Stay Awake is on \(until)." }
    var announceEnabledNoLimit: String { "Stay Awake is on, no time limit." }
    func announceLimit(until: String) -> String { "Stay Awake is on \(until)." }
    var announceNoLimit: String { "Stay Awake is on, no time limit." }
    var announceDisabled: String { "Stay Awake is off." }
    var announceNoticeCleared: String { "Notice cleared." }
    var announceSleepRestored: String { "Sleep restored." }
    var announceCopied: String { "Recovery command copied." }
    var announceCommandCopied: String { "Command copied." }
    func announceNotice(reason: Phrase) -> String { "Stay Awake ended: \(reason.spoken)." }
}
