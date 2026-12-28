import DoppioCore
import DoppioMenu
import Foundation

/// The commands of TerminalCommand in the app's own program: the real helper and lid, Doppio's settings, the answer
/// on standard output (on standard error when the command did not do its job) and the exit code.
enum Terminal {
    /// Runs the command and exits. The client and CommandRunner limit every wait, so an answer always comes.
    static func run(_ command: TerminalCommand, at time: ClockTime?) -> Never {
        let delay: CommandRunner.Delay = { seconds, body in
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: DispatchWorkItem(block: body))
        }
        TerminalRun(command, at: time, client: XPCHelperClient.system(), memory: SettingsMemory(),
                    lid: Clamshell.read, delay: delay, finish: { exit(with: $0) }).start()
        dispatchMain()
    }

    static func exit(with answer: TerminalAnswer) -> Never {
        let output = answer.code == .done ? FileHandle.standardOutput : FileHandle.standardError
        output.write(Data("\(answer.text)\n".utf8))
        Foundation.exit(answer.code.rawValue)
    }
}
