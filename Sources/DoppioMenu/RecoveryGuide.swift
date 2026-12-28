import Foundation

/// The recovery guide as the recovery window shows it, read from RECOVERY.md (RECOVERY.pl.md in Polish): the one
/// source of the guide's text, also the file GitHub shows. It is plain GitHub-flavoured Markdown, of which the window
/// knows "# " the title (with its link to the other language), "## " a section, "### " a heading inside one,
/// paragraphs, numbered steps, bullets, `code`, **bold**, [links](…) and fenced code blocks. A fenced block holds one
/// command: the window gives it a copy button, GitHub its own.
///
/// The first section is the first aid: the window opens on it. Each section may name an SF Symbol in an HTML comment
/// under its heading, `<!-- symbol: lifepreserver -->`: GitHub hides it, and it moves with its section.
///
/// Nothing in the file vanishes from the window: a line the parser does not know (a table, a quote, another HTML
/// comment, a symbol comment out of place) stays where it is, as plain text.
public struct RecoveryGuide: Equatable, Sendable {
    /// The "# " line as written ("Doppio: recovery guide · [Polski](RECOVERY.pl.md)"); the window's title says it.
    public var title: String?
    /// What comes before the first "## " heading.
    public var intro: [Block]
    public var sections: [Section]

    public struct Section: Equatable, Sendable {
        public var heading: [Inline]
        /// The SF Symbol from `<!-- symbol: name -->`; nil without one.
        public var symbol: String?
        public var blocks: [Block]

        public init(heading: [Inline], symbol: String? = nil, blocks: [Block]) {
            self.heading = heading
            self.symbol = symbol
            self.blocks = blocks
        }

        /// Where the section's first command outside its lists is; in the first aid, the command shown largest.
        public var commandIndex: Int? {
            blocks.firstIndex { if case .command = $0 { true } else { false } }
        }
    }

    public indirect enum Block: Equatable, Sendable {
        case paragraph([Inline])
        /// "### " and deeper (and a "# " after the title): a heading inside a section.
        case heading([Inline])
        /// A fenced code block: the command exactly as written, without the fences and without a final newline.
        case command(String)
        /// A numbered list: its first number and each item's blocks.
        case steps(start: Int, items: [[Block]])
        case bullets([[Block]])
        /// A line the parser does not know, as written.
        case text(String)
    }

    public enum Inline: Equatable, Sendable {
        case text(String)
        case code(String)
        case strong(String)
    }

    public init(title: String? = nil, intro: [Block] = [], sections: [Section]) {
        self.title = title
        self.intro = intro
        self.sections = sections
    }

    /// Every command (fenced code block), in the order of the file.
    public var commands: [String] {
        (intro + sections.flatMap(\.blocks)).flatMap(\.commands)
    }

    /// The first aid's command: the first section's first command outside its lists (Section.commandIndex), the one
    /// the window shows largest and copies with Return; nil when there is none.
    public var firstAidCommand: String? {
        guard let section = sections.first, let index = section.commandIndex,
              case .command(let command) = section.blocks[index] else { return nil }
        return command
    }

    /// Where a command may wrap when it is longer than its line: before a word that follows a space outside quotes
    /// and outside `$( … )`. A line then never ends inside "$(id -u)" or 'subsystem == "com.doppio"', nor inside a
    /// path, which has no space. Offsets in UTF-16 units, as the text system counts them.
    public static func commandBreaks(_ command: String) -> Set<Int> {
        var breaks = Set<Int>()
        var single = false
        var double = false
        var depth = 0
        var previous: UInt16 = 0
        for (offset, unit) in command.utf16.enumerated() {
            if offset > 0, previous == 0x20, unit != 0x20, !single, !double, depth == 0 { breaks.insert(offset) }
            switch unit {
            case 0x27 where !double: single.toggle()                                    // '
            case 0x22 where !single: double.toggle()                                    // "
            case 0x28 where !single && (previous == 0x24 || depth > 0): depth += 1      // $( and ( inside it
            case 0x29 where !single && depth > 0: depth -= 1                            // )
            default: break
            }
            previous = unit
        }
        return breaks
    }

    // MARK: Parsing

    public static func parse(_ markdown: String) -> RecoveryGuide {
        var lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
            .map(expandLeadingTabs)
        var title: String?
        if let first = lines.firstIndex(where: { !isBlank($0) }), let text = headingText(lines[first], level: 1) {
            title = text
            lines.removeSubrange(...first)
        }
        // Split at "## " lines outside fenced blocks.
        var intro: [String] = []
        var parts: [(heading: String, lines: [String])] = []
        var fence: String?
        for line in lines {
            if let open = fence {
                if isFence(line, closing: open) { fence = nil }
            } else if let marker = fenceMarker(line) {
                fence = marker
            } else if let heading = headingText(line, level: 2) {
                parts.append((heading, []))
                continue
            }
            if parts.isEmpty { intro.append(line) } else { parts[parts.count - 1].lines.append(line) }
        }
        let sections = parts.map { part -> Section in
            var symbol: String?
            var blocks: [Block] = []
            for block in parseBlocks(part.lines[...]) {
                if case .text(let line) = block, symbol == nil, let name = symbolName(line) {
                    symbol = name
                } else {
                    blocks.append(block)
                }
            }
            return Section(heading: inline(part.heading), symbol: symbol, blocks: blocks)
        }
        return RecoveryGuide(title: title, intro: parseBlocks(intro[...]), sections: sections)
    }

    /// Blocks from lines whose indentation is relative to their container.
    static func parseBlocks(_ lines: ArraySlice<String>) -> [Block] {
        var blocks: [Block] = []
        var i = lines.startIndex
        var paragraph: [String] = []
        func endParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(inline(paragraph.joined(separator: " "))))
            paragraph = []
        }
        while i < lines.endIndex {
            let line = lines[i]
            if isBlank(line) {
                endParagraph()
                i += 1
            } else if let marker = fenceMarker(line) {
                endParagraph()
                let indent = indentation(line)
                var body: [String] = []
                i += 1
                while i < lines.endIndex, !isFence(lines[i], closing: marker) {
                    body.append(dropIndent(lines[i], upTo: indent))
                    i += 1
                }
                if i < lines.endIndex { i += 1 }
                blocks.append(.command(body.joined(separator: "\n")))
            } else if case let (level, text)? = heading(line), level != 2 {
                endParagraph()
                blocks.append(.heading(inline(text)))
                i += 1
            } else if let item = listItem(line) {
                endParagraph()
                let (block, next) = parseList(lines, from: i, kind: item.kind)
                blocks.append(block)
                i = next
            } else if isComment(line) || isOther(line) {
                endParagraph()
                blocks.append(.text(line.trimmingCharacters(in: .whitespaces)))
                i += 1
            } else {
                paragraph.append(line.trimmingCharacters(in: .whitespaces))
                i += 1
            }
        }
        endParagraph()
        return blocks
    }

    private enum ListKind: Equatable {
        case ordered
        case bullet
    }

    private struct ListItem {
        var kind: ListKind
        var number: Int
        /// Where the item's text starts.
        var contentIndent: Int
        var text: String
    }

    /// "1. Text", "2) Text", "- Text", "* Text", "+ Text" (a space or a tab after the mark), at most 3 spaces in.
    private static func listItem(_ line: String) -> ListItem? {
        let indent = indentation(line)
        guard indent <= 3 else { return nil }
        let rest = line.dropFirst(indent)
        if let marker = rest.first, "-*+".contains(marker), let gap = rest.dropFirst().first, gap == " " || gap == "\t" {
            return ListItem(kind: .bullet, number: 0, contentIndent: indent + 2, text: String(rest.dropFirst(2)))
        }
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9, let number = Int(digits) else { return nil }
        let after = rest.dropFirst(digits.count)
        guard let dot = after.first, dot == "." || dot == ")", let gap = after.dropFirst().first, gap == " " || gap == "\t"
        else { return nil }
        return ListItem(kind: .ordered, number: number, contentIndent: indent + digits.count + 2, text: String(after.dropFirst(2)))
    }

    /// A list from `start`: its items, each with the lines indented under it (blank lines inside an item included),
    /// until a line that neither starts an item of the same kind nor belongs to one.
    private static func parseList(_ lines: ArraySlice<String>, from start: Int, kind: ListKind) -> (Block, Int) {
        var items: [[String]] = []
        var first = 1
        var i = start
        while i < lines.endIndex, let item = listItem(lines[i]), item.kind == kind {
            if items.isEmpty { first = item.number }
            var body = [item.text]
            var fence = fenceMarker(item.text)
            i += 1
            while i < lines.endIndex {
                let line = lines[i]
                if isBlank(line) {
                    // A blank line stays in the item when an indented line follows it.
                    var next = i
                    while next < lines.endIndex, isBlank(lines[next]) { next += 1 }
                    guard next < lines.endIndex, indentation(lines[next]) >= item.contentIndent else { break }
                    body.append(contentsOf: Array(repeating: "", count: next - i))
                    i = next
                } else if indentation(line) >= item.contentIndent {
                    let inner = dropIndent(line, upTo: item.contentIndent)
                    if let open = fence {
                        if isFence(inner, closing: open) { fence = nil }
                    } else {
                        fence = fenceMarker(inner)
                    }
                    body.append(inner)
                    i += 1
                } else if fence == nil, listItem(line) == nil, !startsBlock(line), let last = body.last, !isBlank(last),
                          !startsBlock(last) {
                    // A lazy continuation of the item's paragraph.
                    body.append(line.trimmingCharacters(in: .whitespaces))
                    i += 1
                } else {
                    break
                }
            }
            items.append(body)
            // Blank lines between items.
            var next = i
            while next < lines.endIndex, isBlank(lines[next]) { next += 1 }
            guard next < lines.endIndex, let following = listItem(lines[next]), following.kind == kind else { break }
            i = next
        }
        let parsed = items.map { parseBlocks($0[...]) }
        return (kind == .ordered ? .steps(start: first, items: parsed) : .bullets(parsed), i)
    }

    // MARK: Lines

    static func isBlank(_ line: String) -> Bool { line.allSatisfy(\.isWhitespace) }

    /// A tab in a line's indentation as GitHub reads it: to the next multiple of 4 columns. (Inside a fenced block
    /// GitHub keeps a tab past the block's own indentation; here it becomes spaces too, which a command, one line
    /// without indentation, never has.)
    static func expandLeadingTabs(_ line: String) -> String {
        let indent = line.prefix { $0 == " " || $0 == "\t" }
        guard indent.contains("\t") else { return line }
        var columns = 0
        for character in indent { columns = character == "\t" ? (columns / 4 + 1) * 4 : columns + 1 }
        return String(repeating: " ", count: columns) + line.dropFirst(indent.count)
    }

    static func indentation(_ line: String) -> Int { line.prefix { $0 == " " }.count }

    static func dropIndent(_ line: String, upTo count: Int) -> String {
        String(line.dropFirst(min(count, indentation(line))))
    }

    /// "```" or "~~~" (three or more) at most 3 spaces in: the marker that closes it.
    static func fenceMarker(_ line: String) -> String? {
        guard indentation(line) <= 3 else { return nil }
        let rest = line.drop { $0 == " " }
        for mark: Character in ["`", "~"] {
            let run = rest.prefix { $0 == mark }
            if run.count >= 3 { return String(run) }
        }
        return nil
    }

    static func isFence(_ line: String, closing marker: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let mark = marker.first else { return false }
        return trimmed.count >= marker.count && trimmed.allSatisfy { $0 == mark }
    }

    /// "#… text": the level and the text.
    static func heading(_ line: String) -> (Int, String)? {
        guard indentation(line) <= 3 else { return nil }
        let rest = line.drop { $0 == " " }
        let hashes = rest.prefix { $0 == "#" }
        guard (1...6).contains(hashes.count) else { return nil }
        let after = rest.dropFirst(hashes.count)
        guard after.first == " " else { return nil }
        return (hashes.count, after.trimmingCharacters(in: .whitespaces))
    }

    static func headingText(_ line: String, level: Int) -> String? {
        guard let (found, text) = heading(line), found == level else { return nil }
        return text
    }

    static func isComment(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("<!--")
    }

    /// Markdown the window does not render: quotes, tables, rules, HTML.
    static func isOther(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix(">") || trimmed.hasPrefix("|") || trimmed.hasPrefix("<") { return true }
        let rule = trimmed.filter { !$0.isWhitespace }
        return rule.count >= 3 && (rule.allSatisfy { $0 == "-" } || rule.allSatisfy { $0 == "*" } || rule.allSatisfy { $0 == "_" })
    }

    /// A line that ends a paragraph: a fence, a heading, a list item, a comment, other Markdown.
    static func startsBlock(_ line: String) -> Bool {
        fenceMarker(line) != nil || heading(line) != nil || listItem(line) != nil || isComment(line) || isOther(line)
    }

    /// `<!-- symbol: name -->`: the name (letters, digits and dots).
    static func symbolName(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("<!--"), trimmed.hasSuffix("-->") else { return nil }
        let body = trimmed.dropFirst(4).dropLast(3).trimmingCharacters(in: .whitespaces)
        guard body.hasPrefix("symbol:") else { return nil }
        let name = body.dropFirst("symbol:".count).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }) else { return nil }
        return name
    }

    // MARK: Inline

    /// `code` first (its text stays literal), then **bold** and [links](…) in the text between. An unpaired mark
    /// stays as written.
    public static func inline(_ text: String) -> [Inline] {
        var result: [Inline] = []
        func add(_ run: Inline) {
            if case .text(let new) = run, case .text(let old)? = result.last {
                result[result.count - 1] = .text(old + new)
            } else if case .text(let new) = run, new.isEmpty {
                return
            } else {
                result.append(run)
            }
        }
        let parts = text.components(separatedBy: "`")
        for (index, part) in parts.enumerated() {
            let isCode = index % 2 == 1
            if isCode, index == parts.count - 1 {
                // An opening backtick without its pair.
                add(.text("`"))
                emphasis(part).forEach(add)
            } else if isCode {
                add(.code(part))
            } else {
                emphasis(part).forEach(add)
            }
        }
        return result
    }

    private static func emphasis(_ text: String) -> [Inline] {
        let parts = text.components(separatedBy: "**")
        var result: [Inline] = []
        for (index, part) in parts.enumerated() {
            if index % 2 == 1, index < parts.count - 1 {
                result.append(.strong(links(part)))
            } else {
                result.append(.text((index % 2 == 1 ? "**" : "") + links(part)))
            }
        }
        return result
    }

    /// "[text](url)" as its text.
    private static func links(_ text: String) -> String {
        var result = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "[") {
            guard let close = rest[open...].firstIndex(of: "]"), rest.index(after: close) < rest.endIndex,
                  rest[rest.index(after: close)] == "(", let end = rest[close...].firstIndex(of: ")") else { break }
            result += rest[..<open] + rest[rest.index(after: open)..<close]
            rest = rest[rest.index(after: end)...]
        }
        return result + rest
    }

    /// The text of inline runs, without their marks.
    public static func plain(_ runs: [Inline]) -> String {
        runs.map { run in
            switch run {
            case .text(let text), .code(let text), .strong(let text): text
            }
        }.joined()
    }
}

extension RecoveryGuide.Block {
    /// This block's commands, nested ones included, in order.
    public var commands: [String] {
        switch self {
        case .command(let command): [command]
        case .steps(_, let items), .bullets(let items): items.flatMap { $0.flatMap(\.commands) }
        case .paragraph, .heading, .text: []
        }
    }
}
