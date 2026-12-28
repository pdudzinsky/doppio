import Foundation
import Testing
@testable import DoppioMenu

/// `make claude-code` edits the user's own settings of Claude Code, so it must leave everything else in them alone.
/// Every test gives the script a home folder of its own; the real one stays out of it.
@Suite final class ClaudeCodeSetupTests {
    private static let rules = ClaudeCodeIntegrationTests.rules
    private static let sandboxException = ClaudeCodeIntegrationTests.sandboxException
    /// Spaces and letters outside ASCII, which a home folder on another disk can have.
    private let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("doppio setup ąę \(UUID().uuidString)", isDirectory: true)
    private var claude: URL { home.appendingPathComponent(".claude", isDirectory: true) }
    private var settings: URL { claude.appendingPathComponent("settings.json") }
    private var skill: URL { claude.appendingPathComponent("skills/doppio/SKILL.md") }

    init() throws { try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: home) }

    @discardableResult
    private func run(_ environment: [String: String] = [:]) throws -> (code: Int32, output: String) {
        let process = Process(), pipe = Pipe()
        process.executableURL = RecoveryGuideFileTests.url("scripts/claude-code.sh")
        process.environment = ["HOME": home.path].merging(environment) { $1 }
        process.currentDirectoryURL = home
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, output)
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try text.write(to: settings, atomically: false, encoding: .utf8)
    }

    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    private func object(_ text: String) throws -> NSDictionary? {
        try JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary
    }

    /// The list at a path such as `permissions.allow`.
    private func list(_ path: String) throws -> [String]? {
        try object(text(settings))?.value(forKeyPath: path) as? [String]
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    /// Every file under the home folder: nothing else may appear there, not even a temporary file left behind.
    private func files() throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: home.path).filter {
            var folder: ObjCBool = false
            return FileManager.default.fileExists(atPath: home.appendingPathComponent($0).path, isDirectory: &folder) && !folder.boolValue
        }.sorted()
    }

    @Test func setsUpAMacWithoutSettings() throws {
        let result = try run()
        #expect(result.code == 0, "\(result.output)")
        #expect(try text(settings) == """
            {
              "permissions": {
                "allow": [
            \(Self.rules.map { "      \"\($0)\"" }.joined(separator: ",\n"))
                ]
              },
              "sandbox": {
                "excludedCommands": [
                  "\(Self.sandboxException)"
                ]
              }
            }

            """)
        #expect(try permissions(settings) == 0o600, "settings can hold secrets")
        #expect(try text(skill) == RecoveryGuideFileTests.source(ClaudeCodeIntegrationTests.skill))
        #expect(try files() == [".claude/settings.json", ".claude/skills/doppio/SKILL.md"])
        for entry in Self.rules + [Self.sandboxException] {
            #expect(result.output.contains("    \(entry)"), "does not say that it added \(entry)")
        }
    }

    private static let ownSettings = #"""
        {
          "model": "opus",
          "env": {
            "GREETING": "zażółć \"gęślą\" \\n $HOME `id` 🙂",
            "BIG": 12345678901234567890
          },
          "sandbox": {
            "excludedCommands": [
              "docker *"
            ],
            "enabled": true
          },
          "permissions": {
            "deny": [
              "Read(./.env)"
            ],
            "allow": [
              "Bash(npm test)"
            ],
            "defaultMode": "default"
          },
          "alwaysThinkingEnabled": false,
          "hooks": {}
        }

        """#

    /// The whole text is compared, so the order, the numbers and the escapes count too.
    @Test func leavesTheOtherSettingsAsTheyAre() throws {
        try write(Self.ownSettings)
        #expect(try run().code == 0)
        let rules = Self.rules.map { "\"\($0)\",\n      " }.joined()
        #expect(try text(settings) == Self.ownSettings
            .replacingOccurrences(of: #""Bash(npm test)""#, with: rules + #""Bash(npm test)""#)
            .replacingOccurrences(of: #""docker *""#, with: "\"\(Self.sandboxException)\",\n      \"docker *\""))
    }

    /// What the README says under Uninstall. A comma left at the end of a list would break the user's whole file.
    @Test func itsLinesCanBeDeletedByHand() throws {
        try write(Self.ownSettings)
        try run()
        try write(try text(settings).components(separatedBy: "\n").filter { !$0.contains("Doppio") }.joined(separator: "\n"))
        #expect(try text(settings) == Self.ownSettings)
        try write("{}")
        try run()
        try write(try text(settings).components(separatedBy: "\n").filter { !$0.contains("Doppio") }.joined(separator: "\n"))
        #expect(try object(text(settings)) == ["permissions": ["allow": []], "sandbox": ["excludedCommands": []]])
    }

    /// Also with a layout of the user's own: a file that needs nothing is not written at all.
    @Test func aSecondRunChangesNothing() throws {
        try run()
        let compact = try text(settings).components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.joined()
        try write(compact)
        let before = try FileManager.default.attributesOfItem(atPath: settings.path)
        let result = try run()
        let after = try FileManager.default.attributesOfItem(atPath: settings.path)
        #expect(result.code == 0 && result.output.contains("already have the entries") && result.output.contains("up to date"))
        #expect(try text(settings) == compact)
        #expect(before[.systemFileNumber] as? Int == after[.systemFileNumber] as? Int)
        #expect(before[.modificationDate] as? Date == after[.modificationDate] as? Date)
    }

    @Test func addsOnlyWhatIsMissing() throws {
        try write(#"{"permissions": {"allow": ["Bash(ls)", "\#(Self.rules[2])"]}, "sandbox": {"excludedCommands": ["\#(Self.sandboxException)"]}}"#)
        let output = try run().output
        #expect(try list("permissions.allow") == [Self.rules[0], Self.rules[1], "Bash(ls)", Self.rules[2]])
        #expect(try list("sandbox.excludedCommands") == [Self.sandboxException])
        #expect(output.contains(Self.rules[0]) && !output.contains(Self.rules[2]) && !output.contains(Self.sandboxException))
    }

    /// The exception is there for a sandbox turned on later or only in a project; turning it on is up to the user.
    @Test(arguments: [#"{"enabled": true}"#, #"{"enabled": false}"#, "{}", "null"])
    func doesNotTurnTheSandboxOnOrOff(_ sandbox: String) throws {
        try write(#"{"sandbox": \#(sandbox)}"#)
        let enabled = try object(text(settings))?.value(forKeyPath: "sandbox") as? NSDictionary
        #expect(try run().code == 0)
        let after = try object(text(settings))?["sandbox"] as? NSDictionary
        #expect(after?["enabled"] as? Bool == enabled?["enabled"] as? Bool)
        #expect(after?["excludedCommands"] as? [String] == [Self.sandboxException])
    }

    @Test(arguments: ["", "\n", "{}", "null"])
    func takesAnEmptyFileAsNoSettings(_ empty: String) throws {
        try write(empty)
        #expect(try run().code == 0)
        #expect(try list("permissions.allow") == Self.rules)
    }

    /// Settings that Claude Code itself could not read, or that would lose something.
    @Test(arguments: [
        #"{"permissions": {"#, "{} // a comment", "{} {}", "[]", #""text""#,
        #"{"permissions": []}"#, #"{"permissions": {"allow": "Bash(ls)"}}"#, #"{"sandbox": true}"#, #"{"sandbox": {"excludedCommands": {}}}"#,
    ])
    func stopsAtSettingsItCannotRead(_ broken: String) throws {
        try write(broken)
        let result = try run()
        #expect(result.code == 1)
        #expect(result.output.contains(settings.path) && result.output.contains("nothing was changed"), "\(result.output)")
        #expect(try text(settings) == broken)
        #expect(try files() == [".claude/settings.json"])
    }

    enum Guarded: CaseIterable { case readOnlyFolder, readOnlyFile, unreadableFile, lockedFile, readOnlySkills }

    /// What its owner protects stays as it is, and no copy of it stays behind.
    @Test(arguments: Guarded.allCases) func leavesProtectedSettingsAlone(_ guarded: Guarded) throws {
        try write("{}")
        let skills = claude.appendingPathComponent("skills")
        try FileManager.default.createDirectory(at: skills, withIntermediateDirectories: true)
        let (path, on, off): (String, [FileAttributeKey: Any], [FileAttributeKey: Any]) = switch guarded {
        case .readOnlyFolder: (claude.path, [.posixPermissions: 0o500], [.posixPermissions: 0o700])
        case .readOnlyFile: (settings.path, [.posixPermissions: 0o400], [.posixPermissions: 0o600])
        case .unreadableFile: (settings.path, [.posixPermissions: 0], [.posixPermissions: 0o600])
        case .lockedFile: (settings.path, [.immutable: true], [.immutable: false])
        case .readOnlySkills: (skills.path, [.posixPermissions: 0o500], [.posixPermissions: 0o700])
        }
        try FileManager.default.setAttributes(on, ofItemAtPath: path)
        let result = try run()
        try FileManager.default.setAttributes(off, ofItemAtPath: path)
        #expect(result.code == 1 && result.output.contains("nothing was changed"), "\(result.output)")
        #expect(try text(settings) == "{}")
        #expect(try files() == [".claude/settings.json"])
    }

    /// Dotfiles are often a link to a folder under version control.
    @Test(arguments: [0o600, 0o644]) func keepsALinkAndThePermissions(_ mode: Int) throws {
        let dotfiles = home.appendingPathComponent("dotfiles", isDirectory: true)
        let file = dotfiles.appendingPathComponent("claude settings.json")
        try FileManager.default.createDirectory(at: dotfiles, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try "{}".write(to: file, atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
        try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: "../dotfiles/claude settings.json")
        #expect(try run().code == 0)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path) == "../dotfiles/claude settings.json")
        #expect(try permissions(file) == mode)
        #expect(try list("permissions.allow") == Self.rules)
        #expect(try files() == [".claude/settings.json", ".claude/skills/doppio/SKILL.md", "dotfiles/claude settings.json"])
    }

    @Test func stopsAtALinkToAMissingFile() throws {
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: "../moved/settings.json")
        let result = try run()
        #expect(result.code == 1 && result.output.contains("nothing was changed"), "\(result.output)")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path) == "../moved/settings.json")
        #expect(try files() == [])
    }

    @Test func replacesAnOlderSkill() throws {
        try FileManager.default.createDirectory(at: skill.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "old".write(to: skill, atomically: false, encoding: .utf8)
        #expect(try run().code == 0)
        #expect(try text(skill) == RecoveryGuideFileTests.source(ClaudeCodeIntegrationTests.skill))
    }

    /// Claude Code reads both the settings and the skills from there when this is set.
    @Test func goesToTheFolderClaudeCodeUses() throws {
        #expect(try run(["CLAUDE_CONFIG_DIR": home.appendingPathComponent("elsewhere").path]).code == 0)
        #expect(try files() == ["elsewhere/settings.json", "elsewhere/skills/doppio/SKILL.md"])
    }

    /// zsh leaves the ~ in `make claude-code CLAUDE_CONFIG_DIR=~/other` as it is: it would become a folder named “~”.
    @Test(arguments: ["~/other", "other"]) func refusesAFolderWithoutItsFullPath(_ folder: String) throws {
        let result = try run(["CLAUDE_CONFIG_DIR": folder])
        #expect(result.code == 1 && result.output.contains("nothing was changed"), "\(result.output)")
        #expect(try files() == [])
    }

    /// The script looks for this text in the installed app to see whether it knows the commands.
    @Test func recognisesAnAppWithTheCommands() throws {
        let marker = try #require(try RecoveryGuideFileTests.source("scripts/claude-code.sh").firstMatch(of: #/grep -q '(.+)' "\$PROGRAM"/#)).1
        #expect(TerminalCommand.usage.contains(marker))
    }
}
