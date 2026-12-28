import AppKit
import DoppioMenu

// Doppio: the menu-bar app. `--mock-helper` runs the daemon's logic inside the app (nothing changes
// on the Mac); `--snapshot DIR` renders the menu's header, icons and windows to PNG files, writes the menu's
// structure to menus.txt and quits. `sleep`, `cancel` and `status` are commands (TerminalCommand): the program
// answers and exits before there is an app.

// Top-level code runs on the main thread.
MainActor.assumeIsolated {
    let arguments = CommandLine.arguments
    switch TerminalCommand.request(Array(arguments.dropFirst())) {
    case .app: break
    case .command(let command, let time): Terminal.run(command, at: time)
    case .help: Terminal.exit(with: TerminalAnswer(TerminalCommand.usage, .done))
    case .misuse: Terminal.exit(with: TerminalAnswer(TerminalCommand.usage, .misuse))
    }

    let application = NSApplication.shared
    // The UI language, read once: Polish when macOS picks Doppio's Polish localization, English otherwise. Clock
    // times, dates and the time window's picker follow the user's region and 12/24-hour setting, in that language.
    let language = Language(preferredLocalizations: Bundle.main.preferredLocalizations)
    let text = MenuText(language, locale: .autoupdatingCurrent, calendar: .autoupdatingCurrent)

    if let index = arguments.firstIndex(of: "--snapshot"), index + 1 < arguments.count {
        let delegate = SnapshotDelegate(directory: URL(fileURLWithPath: arguments[index + 1]), text: text)
        application.delegate = delegate
        application.setActivationPolicy(.prohibited)
        application.run()
    } else {
        let delegate = AppDelegate(mock: arguments.contains("--mock-helper"), text: text)
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}
