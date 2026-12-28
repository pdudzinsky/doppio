import Foundation
import Testing
@testable import DoppioMenu

/// The skill and both READMEs give the commands as the program knows them. A wrong path or word would first show
/// while the owner is away: as a permission prompt, or as a Mac that stays awake.
@Suite struct ClaudeCodeIntegrationTests {
    static let program = "/Applications/Doppio.app/Contents/MacOS/Doppio"
    static let skill = "integrations/claude-code/doppio/SKILL.md"

    @Test(arguments: [skill, "README.md", "README.pl.md"])
    func givesEveryCommandAsTheProgramTakesIt(_ file: String) throws {
        let commands = try RecoveryGuideFileTests.source(file)
            .matches(of: #/`\/Applications\/Doppio\.app\/Contents\/MacOS\/Doppio ([^`]+)`/#)
            .map { TerminalCommand.request($0.1.components(separatedBy: " ")) }
        #expect(commands == [.command(.sleep), .command(.sleep, at: ClockTime(hour: 23, minute: 30)), .command(.cancel),
                             .command(.status)])
    }

    /// The star stands for the time. After a space it also allows `sleep` alone.
    static let rules = TerminalCommand.allCases.map { "Bash(\(program) \($0.rawValue)\($0 == .sleep ? " *" : ""))" }
    static let sandboxException = "\(program) *"

    @Test(arguments: ["README.md", "README.pl.md"])
    func settingsAllowExactlyTheCommands(_ file: String) throws {
        let blocks = try RecoveryGuideFileTests.source(file)
            .matches(of: #/```json\n(.*?)\n *```/#.dotMatchesNewlines())
            .map { try JSONSerialization.jsonObject(with: Data($0.1.utf8)) as? [String: [String: [String]]] }
        #expect(blocks == [["permissions": ["allow": Self.rules], "sandbox": ["excludedCommands": [Self.sandboxException]]]])
    }

    @Test func theProgramIsWhereTheInstallerPutsIt() throws {
        #expect(try RecoveryGuideFileTests.source("scripts/install.sh").contains("\nAPP_DST=/Applications/Doppio.app\n"))
        let plist = try PropertyListSerialization.propertyList(
            from: Data(RecoveryGuideFileTests.source("Resources/Info.plist").utf8), format: nil) as? [String: Any]
        #expect(plist?["CFBundleExecutable"] as? String == "Doppio")
    }

    /// A skill needs the name of its folder, and a description of at most 1024 characters.
    @Test func theSkillCanBeLoaded() throws {
        let front = try RecoveryGuideFileTests.source(Self.skill)
            .firstMatch(of: #/\A---\nname: (.+)\ndescription: (.+)\n---\n/#)
        let skill = try #require(front, "no front matter")
        #expect(skill.1 == "doppio")
        #expect(skill.2.count <= 1024)
        // In plain YAML a colon with a space, or a space with "#", would end the text.
        #expect(!skill.2.contains(": ") && !skill.2.contains(" #"))
    }
}
