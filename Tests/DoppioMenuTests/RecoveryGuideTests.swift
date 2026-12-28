import AppKit
import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// RECOVERY.md and RECOVERY.pl.md as the recovery window reads them: the same structure and the same commands in both
/// languages, every command of the list below, and nothing that vanishes on the way.
@Suite struct RecoveryGuideFileTests {
    typealias Block = RecoveryGuide.Block

    /// The guide's commands, byte for byte: an edit of the guide may move them, never change or add one.
    static let commands: Set<String> = [
        "make install",
        "pmset -g | grep SleepDisabled",
        "sudo pmset -a disablesleep 0",
        "sudo launchctl bootout system/com.doppio.helper",
        "launchctl bootout gui/$(id -u)/com.doppio.app",
        "sudo launchctl disable system/com.doppio.helper",
        "sudo launchctl enable system/com.doppio.helper",
        "sudo launchctl bootstrap system /Library/LaunchDaemons/com.doppio.helper.plist",
        "make uninstall",
        "sudo ./scripts/uninstall.sh",
        "log show --last 1d --predicate 'subsystem == \"com.doppio\"'",
    ]

    /// The only `code` in the text that is not a command: the helper's state folder.
    static let stateFolder = "/Library/Application Support/Doppio"

    static func url(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(name)
    }

    static func source(_ name: String) throws -> String { try String(contentsOf: url(name), encoding: .utf8) }

    static func guide(_ name: String) throws -> RecoveryGuide { RecoveryGuide.parse(try source(name)) }

    static let files = ["RECOVERY.md", "RECOVERY.pl.md"]

    @Test func bothLanguagesHaveTheSameStructure() throws {
        let english = try Self.guide("RECOVERY.md")
        let polish = try Self.guide("RECOVERY.pl.md")
        #expect(english.sections.count == 5)
        #expect(shape(english) == shape(polish))
        #expect(english.commands == polish.commands)
        #expect(english.sections.map(\.symbol) == polish.sections.map(\.symbol))
        #expect(english.intro.isEmpty && polish.intro.isEmpty)
    }

    @Test(arguments: files)
    func everyCommandSurvivesAndNoneIsNew(_ file: String) throws {
        let guide = try Self.guide(file)
        #expect(Set(guide.commands) == Self.commands, "\(file): \(Set(guide.commands).symmetricDifference(Self.commands))")
        for command in guide.commands {
            // One line, no prompt sign, nothing around it: what the copy button copies.
            #expect(!command.contains("\n") && !command.hasPrefix("$") && command == command.trimmingCharacters(in: .whitespaces))
        }
        // `code` inside sentences names the state folder and nothing else: no command hides there.
        #expect(codeSpans(guide) == [Self.stateFolder])
    }

    /// The window opens on the first section: the recovery command, largest, and Open Terminal beside step 1.
    @Test(arguments: files)
    func theFirstAidRestoresSleep(_ file: String) throws {
        let guide = try Self.guide(file)
        let firstAid = try #require(guide.sections.first)
        #expect(guide.firstAidCommand == MenuText.recoveryCommand)
        #expect(firstAid.symbol == "lifepreserver")
        guard case .steps(1, let items)? = firstAid.blocks.first(where: { if case .steps = $0 { true } else { false } }) else {
            Issue.record("\(file): the first aid has no steps")
            return
        }
        #expect(items.count == 3)
        guard case .paragraph(let step)? = items.first?.first else {
            Issue.record("\(file): step 1 is not a sentence")
            return
        }
        #expect(RecoveryGuide.plain(step).contains("Terminal"))
        // Every section names a symbol macOS has: a misspelt one would show a question mark in its tile.
        for section in guide.sections {
            let symbol = try #require(section.symbol)
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(file): \(symbol)")
        }
    }

    /// A long command wraps only between its words: never inside a path, "$(id -u)" or a quoted predicate.
    @Test(arguments: files)
    func everyCommandWrapsOnlyBetweenWords(_ file: String) throws {
        for command in try Self.guide(file).commands {
            let units = Array(command.utf16)
            for offset in RecoveryGuide.commandBreaks(command) {
                #expect(units[offset - 1] == 0x20 && units[offset] != 0x20, "\(file): \(command) at \(offset)")
            }
            // Every word of the command outside quotes and $( … ) may start a line; nothing else may.
            let words = command.split(separator: " ").count
            let quoted = command.contains("'") || command.contains("$(")
            #expect(quoted || RecoveryGuide.commandBreaks(command).count == words - 1, "\(file): \(command)")
        }
    }

    /// The guide quotes the menu in the app's own words.
    @Test func theQuotesAreTheMenusWords() throws {
        let english = try Self.source("RECOVERY.md")
        let polish = try Self.source("RECOVERY.pl.md")
        let problems: [LinkProblem] = [.notRunning, .notResponding, .otherVersion, .unreadable]
        for problem in problems {
            #expect(english.contains("“\(English().title(problem))”"), "\(problem)")
            #expect(polish.contains("„\(Polish().title(problem))”"), "\(problem)")
        }
        #expect(english.contains("“\(English().blockerSaveError)”"))
        #expect(polish.contains("„\(Polish().blockerSaveError)”"))
        #expect(english.contains("“\(English().blockerUnavailable)”"))
        #expect(polish.contains("„\(Polish().blockerUnavailable)”"))
        // The menu's own command for stopping the app (English names a command without quotes).
        #expect(english.contains("choose \(English().quit) in the Doppio menu"))
        #expect(polish.contains("„\(Polish().quit)” w menu Doppio"))
    }

    /// Every line of the file reaches the window: as a heading, a sentence, a command or plain text. Only the
    /// title (the window's title says it), the fences and the symbol comments are not shown as written.
    @Test(arguments: files)
    func nothingVanishes(_ file: String) throws {
        let source = try Self.source(file)
        let shown = text(RecoveryGuide.parse(source))
        for (index, line) in source.components(separatedBy: "\n").enumerated() where index > 0 {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("```") || RecoveryGuide.symbolName(trimmed) != nil { continue }
            #expect(shown.contains(visible(trimmed)), "\(file):\(index + 1): \(trimmed)")
        }
    }

    // MARK: Helpers

    func shape(_ guide: RecoveryGuide) -> [String] {
        guide.sections.map { "\($0.symbol ?? "-"): " + $0.blocks.map(shape).joined(separator: " ") }
    }

    func shape(_ block: Block) -> String {
        switch block {
        case .paragraph(let runs): "P\(runs.filter { if case .code = $0 { true } else { false } }.count)"
        case .heading: "H"
        case .command(let command): "C(\(command))"
        case .steps(let start, let items): "S\(start)[" + items.map { $0.map(shape).joined(separator: " ") }.joined(separator: " | ") + "]"
        case .bullets(let items): "B[" + items.map { $0.map(shape).joined(separator: " ") }.joined(separator: " | ") + "]"
        case .text(let text): "T(\(text))"
        }
    }

    func codeSpans(_ guide: RecoveryGuide) -> Set<String> {
        func spans(_ runs: [RecoveryGuide.Inline]) -> [String] {
            runs.compactMap { if case .code(let code) = $0 { code } else { nil } }
        }
        func spans(_ block: Block) -> [String] {
            switch block {
            case .paragraph(let runs), .heading(let runs): spans(runs)
            case .steps(_, let items), .bullets(let items): items.flatMap { $0.flatMap(spans) }
            case .command, .text: []
            }
        }
        return Set(guide.sections.flatMap { spans($0.heading) + $0.blocks.flatMap(spans) })
    }

    /// Everything the window shows, as plain text.
    func text(_ guide: RecoveryGuide) -> String {
        func lines(_ block: Block) -> [String] {
            switch block {
            case .paragraph(let runs), .heading(let runs): [RecoveryGuide.plain(runs)]
            case .command(let command), .text(let command): [command]
            case .steps(_, let items), .bullets(let items): items.flatMap { $0.flatMap(lines) }
            }
        }
        return (guide.intro.flatMap(lines) + guide.sections.flatMap { [RecoveryGuide.plain($0.heading)] + $0.blocks.flatMap(lines) })
            .joined(separator: "\n")
    }

    /// A source line as the window shows it: without its heading or list mark and without inline marks.
    func visible(_ line: String) -> String {
        var rest = Substring(line)
        if let found = RecoveryGuide.heading(String(rest)) { rest = Substring(found.1) }
        if let marker = rest.firstIndex(of: " "), rest[..<marker].allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }) {
            rest = rest[rest.index(after: marker)...]
        }
        return RecoveryGuide.plain(RecoveryGuide.inline(String(rest)))
    }
}

/// The Markdown the parser knows, and what it does with the rest.
@Suite struct RecoveryGuideParserTests {
    typealias Block = RecoveryGuide.Block

    @Test func sectionsSymbolsAndBlocks() {
        let guide = RecoveryGuide.parse("""
        # Title · [Other](OTHER.md)

        ## First aid?
        <!-- symbol: lifepreserver -->

        Restore it
        with this:

        ```
        sudo pmset -a disablesleep 0
        ```

        1. Open Terminal.
        2. Paste it:

           ```sh
           echo one
           ```

           Then **wait** for `done`.
        3. Done.

        ## Second
        ### Inside
        - one
        - two
        """)
        #expect(guide.title == "Title · [Other](OTHER.md)")
        #expect(guide.intro.isEmpty)
        #expect(guide.sections.count == 2)
        #expect(guide.sections[0].heading == [.text("First aid?")])
        #expect(guide.sections[0].symbol == "lifepreserver")
        #expect(guide.sections[0].blocks == [
            .paragraph([.text("Restore it with this:")]),
            .command("sudo pmset -a disablesleep 0"),
            .steps(start: 1, items: [
                [.paragraph([.text("Open Terminal.")])],
                [.paragraph([.text("Paste it:")]), .command("echo one"),
                 .paragraph([.text("Then "), .strong("wait"), .text(" for "), .code("done"), .text(".")])],
                [.paragraph([.text("Done.")])],
            ]),
        ])
        #expect(guide.sections[1].symbol == nil)
        #expect(guide.sections[1].blocks == [
            .heading([.text("Inside")]),
            .bullets([[.paragraph([.text("one")])], [.paragraph([.text("two")])]]),
        ])
        #expect(guide.commands == ["sudo pmset -a disablesleep 0", "echo one"])
        #expect(guide.firstAidCommand == "sudo pmset -a disablesleep 0")
    }

    /// Unknown Markdown stays, as written: a table, a quote, a rule, HTML, a comment, a second symbol.
    @Test func unknownMarkdownStaysAsText() {
        let guide = RecoveryGuide.parse("""
        Before any section.

        ## One
        <!-- symbol: power -->
        <!-- symbol: second -->
        | a | b |
        > quoted
        ---
        <b>bold</b>
        <!-- a note -->
        *not bold* and __not either__
        """)
        #expect(guide.title == nil)
        #expect(guide.intro == [.paragraph([.text("Before any section.")])])
        #expect(guide.sections[0].symbol == "power")
        #expect(guide.sections[0].blocks == [
            .text("<!-- symbol: second -->"), .text("| a | b |"), .text("> quoted"), .text("---"), .text("<b>bold</b>"),
            .text("<!-- a note -->"), .paragraph([.text("*not bold* and __not either__")]),
        ])
    }

    @Test func inlineMarks() {
        #expect(RecoveryGuide.inline("a `b` **c** [d](e)") == [.text("a "), .code("b"), .text(" "), .strong("c"), .text(" d")])
        // Unpaired marks stay.
        #expect(RecoveryGuide.inline("a `b") == [.text("a `b")])
        #expect(RecoveryGuide.inline("a **b") == [.text("a **b")])
        // Inside `code` nothing is a mark.
        #expect(RecoveryGuide.inline("`**x** [y](z)`") == [.code("**x** [y](z)")])
        #expect(RecoveryGuide.plain(RecoveryGuide.inline("Run `make install` **now**")) == "Run make install now")
    }

    /// A command keeps its exact text: inner indentation, quotes, `$(…)`, a "#" line, no final newline.
    @Test func commandsAreLiteral() {
        let guide = RecoveryGuide.parse("""
        ## S
        ~~~
        log show --predicate 'subsystem == "com.doppio"'
        ## not a heading
        ~~~

        1. Step:
           ```
             launchctl bootout gui/$(id -u)/com.doppio.app
           ```
        """)
        #expect(guide.sections.count == 1)
        #expect(guide.commands == ["log show --predicate 'subsystem == \"com.doppio\"'\n## not a heading",
                                   "  launchctl bootout gui/$(id -u)/com.doppio.app"])
    }

    /// Where a command may wrap: after a space, never inside quotes or $( … ).
    @Test func commandBreaks() {
        #expect(RecoveryGuide.commandBreaks("sudo launchctl bootstrap system /Library/LaunchDaemons/com.doppio.helper.plist")
                == [5, 15, 25, 32])
        // Not before "-u)": "gui/$(id -u)/com.doppio.app" stays whole.
        #expect(RecoveryGuide.commandBreaks("launchctl bootout gui/$(id -u)/com.doppio.app") == [10, 18])
        // Not inside 'subsystem == "com.doppio"'.
        #expect(RecoveryGuide.commandBreaks("log show --last 1d --predicate 'subsystem == \"com.doppio\"'") == [4, 9, 16, 19, 31])
        #expect(RecoveryGuide.commandBreaks("echo $(a (b c) d) e") == [5, 18])
        #expect(RecoveryGuide.commandBreaks("echo \"it's  here\" now") == [5, 18])
        #expect(RecoveryGuide.commandBreaks("make").isEmpty)
    }

    /// The first aid's command is its first command outside its lists, the one the window shows largest and copies
    /// with Return: one inside a step is not, and without one there is none.
    @Test func theFirstAidCommandIsOutsideTheLists() {
        let nested = RecoveryGuide.parse("""
        ## First aid?
        1. Paste this:

           ```
           sudo pmset -a disablesleep 0
           ```

        ```
        pmset -g | grep SleepDisabled
        ```
        """)
        #expect(nested.sections[0].commandIndex == 1)
        #expect(nested.firstAidCommand == "pmset -g | grep SleepDisabled")
        #expect(RecoveryGuide.parse("## A\n1. Step\n").firstAidCommand == nil)
        #expect(RecoveryGuide.parse("Only an introduction.\n").firstAidCommand == nil)
    }

    /// A tab in the indentation counts as on GitHub (to the next multiple of 4 columns), also after a list mark: a
    /// command indented with a tab stays the step's command.
    @Test func tabsIndentAsOnGitHub() {
        let guide = RecoveryGuide.parse("## S\n1.\tStep:\n\t```\n\tsudo pmset -a disablesleep 0\n\t```\n2.\tNext\n\t-\tone\n\t- two\n")
        #expect(guide.sections[0].blocks == [
            .steps(start: 1, items: [
                [.paragraph([.text("Step:")]), .command("sudo pmset -a disablesleep 0")],
                [.paragraph([.text("Next")]), .bullets([[.paragraph([.text("one")])], [.paragraph([.text("two")])]])],
            ]),
        ])
        #expect(guide.commands == ["sudo pmset -a disablesleep 0"])
        #expect(RecoveryGuide.expandLeadingTabs("  \tx\ty") == "    x\ty")
    }

    /// Lists: numbers that start elsewhere, loose items, lazy lines, and a list that ends at a paragraph.
    @Test func lists() {
        let guide = RecoveryGuide.parse("""
        ## S
        3. Three
        continued lazily

        4. Four

        After the list.
        """)
        #expect(guide.sections[0].blocks == [
            .steps(start: 3, items: [[.paragraph([.text("Three continued lazily")])], [.paragraph([.text("Four")])]]),
            .paragraph([.text("After the list.")]),
        ])
    }
}
