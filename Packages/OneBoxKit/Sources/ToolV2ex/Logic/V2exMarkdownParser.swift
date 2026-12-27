import Foundation

/// V2exMarkdownAlign 是表格列的对齐方式。
enum V2exMarkdownAlign: Sendable, Equatable {
    case leading
    case center
    case trailing
}

/// V2exMarkdownInline 是 Markdown 的正文与回复里出现的行内元素。
indirect enum V2exMarkdownInline: Sendable, Equatable {
    case text(String)
    case strong([V2exMarkdownInline])
    case emphasis([V2exMarkdownInline])
    case strikethrough([V2exMarkdownInline])
    case code(String)
    case link([V2exMarkdownInline], href: String)
    case image(url: String, alt: String)
    case lineBreak
}

/// V2exMarkdownTable 是一张表：表头、各行与列对齐都已规整到同样的列数。
struct V2exMarkdownTable: Sendable, Equatable {
    let header: [[V2exMarkdownInline]]
    let rows: [[[V2exMarkdownInline]]]
    let alignments: [V2exMarkdownAlign]
}

/// V2exMarkdownBlock 是 Markdown 的块级元素。
indirect enum V2exMarkdownBlock: Sendable, Equatable {
    case paragraph([V2exMarkdownInline])
    case heading(level: Int, [V2exMarkdownInline])
    case code(String)
    case quote([V2exMarkdownBlock])
    case list(ordered: Bool, start: Int, items: [[V2exMarkdownBlock]])
    case table(V2exMarkdownTable)
    case rule
}

/// V2exMarkdownParser 是给 V2EX 正文与回复用的安全 Markdown 解析器。
/// V2EX 的内容来自第三方，又不允许给这个应用引入 swift-markdown（只有 Agent 能用），所以这里只认常见的 GFM 语法，
/// 原始 HTML 一律当文字；解析全是线性的、嵌套有上限，不会因为恶意输入把栈用光。
enum V2exMarkdownParser {
    private static let maxDepth = 8
    private static let maxInlineDepth = 8

    static func parse(_ source: String) -> [V2exMarkdownBlock] {
        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return parseBlocks(lines: normalized.components(separatedBy: "\n"), depth: 0)
    }

    // MARK: 块级

    private static func parseBlocks(lines: [String], depth: Int) -> [V2exMarkdownBlock] {
        guard depth <= maxDepth else {
            let text = lines.joined(separator: "\n")
            return text.isEmpty ? [] : [.paragraph(parseInline(text))]
        }
        var blocks: [V2exMarkdownBlock] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if isBlank(line) {
                index += 1
                continue
            }
            if let fence = fenceStart(line) {
                let (code, next) = consumeFence(lines: lines, from: index, fence: fence)
                blocks.append(.code(code))
                index = next
                continue
            }
            if let heading = headingLine(line) {
                blocks.append(.heading(level: heading.level, parseInline(heading.text)))
                index += 1
                continue
            }
            if isHorizontalRule(line) {
                blocks.append(.rule)
                index += 1
                continue
            }
            if isBlockquoteLine(line) {
                var quoted: [String] = []
                while index < lines.count, isBlockquoteLine(lines[index]) {
                    quoted.append(stripBlockquoteMarker(lines[index]))
                    index += 1
                }
                blocks.append(.quote(parseBlocks(lines: quoted, depth: depth + 1)))
                continue
            }
            if indentWidth(line) >= 4 {
                let (code, next) = consumeIndentedCode(lines: lines, from: index)
                blocks.append(.code(code))
                index = next
                continue
            }
            if tableHeader(lines, at: index) {
                let consumed = consumeTable(lines: lines, from: index)
                if let table = consumed.0 {
                    blocks.append(.table(table))
                    index = consumed.1
                    continue
                }
            }
            if listMarker(line, requireShallow: true) != nil {
                let (items, next) = consumeList(lines: lines, from: index, depth: depth)
                if !items.isEmpty {
                    let ordered = listMarker(lines[index], requireShallow: true)?.ordered ?? false
                    let start = listMarker(lines[index], requireShallow: true)?.start ?? 1
                    blocks.append(.list(ordered: ordered, start: start, items: items))
                    index = max(next, index + 1)
                    continue
                }
            }
            // 段落：一直收行到空行或下一个块级结构开始。
            var paragraphLines: [String] = [line]
            index += 1
            while index < lines.count {
                let next = lines[index]
                if isBlank(next) || isBlockStart(next) {
                    break
                }
                paragraphLines.append(next)
                index += 1
            }
            blocks.append(.paragraph(parseInline(paragraphLines.joined(separator: "\n"))))
        }
        return blocks
    }

    private static func isBlockStart(_ line: String) -> Bool {
        if fenceStart(line) != nil || headingLine(line) != nil || isHorizontalRule(line)
            || isBlockquoteLine(line)
        {
            return true
        }
        if indentWidth(line) >= 4 { return true }
        if listMarker(line, requireShallow: true) != nil { return true }
        return false
    }

    private static func isBlank(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func indentWidth(_ line: String) -> Int {
        var width = 0
        for char in line {
            if char == " " {
                width += 1
            } else if char == "\t" {
                width += 4
            } else {
                break
            }
        }
        return width
    }

    private static func stripLeadingSpaces(_ line: String, max count: Int) -> String {
        var dropped = 0
        var start = line.startIndex
        while start < line.endIndex, dropped < count {
            let char = line[start]
            if char == " " {
                dropped += 1
            } else if char == "\t" {
                dropped += 4
            } else {
                break
            }
            start = line.index(after: start)
        }
        return String(line[start...])
    }

    private static func dropUpToSpaces(_ line: String, count: Int) -> String {
        var dropped = 0
        var start = line.startIndex
        while start < line.endIndex, dropped < count {
            let char = line[start]
            if char == " " {
                dropped += 1
            } else if char == "\t" {
                dropped += 4
            } else {
                break
            }
            start = line.index(after: start)
        }
        return String(line[start...])
    }

    private static func fenceStart(_ line: String) -> (char: Character, count: Int)? {
        let trimmed = stripLeadingSpaces(line, max: 3)
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let count = trimmed.prefix { $0 == first }.count
        guard count >= 3 else { return nil }
        // 反引号围栏的语言标记里不能再有反引号。
        if first == "`" {
            let rest = trimmed.dropFirst(count)
            if rest.contains("`") { return nil }
        }
        return (first, count)
    }

    private static func consumeFence(lines: [String], from start: Int, fence: (char: Character, count: Int))
        -> (String, Int)
    {
        var body: [String] = []
        var index = start + 1
        while index < lines.count {
            let trimmed = stripLeadingSpaces(lines[index], max: 3)
            if trimmed.first == fence.char {
                let run = trimmed.prefix { $0 == fence.char }.count
                let rest = trimmed.dropFirst(run).trimmingCharacters(in: .whitespaces)
                if run >= fence.count, rest.isEmpty {
                    index += 1
                    break
                }
            }
            body.append(lines[index])
            index += 1
        }
        return (body.joined(separator: "\n"), index)
    }

    private static func headingLine(_ line: String) -> (level: Int, text: String)? {
        let trimmed = stripLeadingSpaces(line, max: 3)
        guard trimmed.first == "#" else { return nil }
        let level = trimmed.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = trimmed.dropFirst(level)
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // 去掉结尾可选的 `#`。
        if let hashRange = text.range(of: #"\s+#+\s*$"#, options: .regularExpression) {
            text.removeSubrange(hashRange)
            text = text.trimmingCharacters(in: .whitespaces)
        } else if text.allSatisfy({ $0 == "#" }) {
            text = ""
        }
        return (level, text)
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let trimmed = stripLeadingSpaces(line, max: 3).trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else { return false }
        let compact = trimmed.filter { $0 != " " && $0 != "\t" }
        guard let first = compact.first, first == "-" || first == "*" || first == "_" else { return false }
        return compact.count >= 3 && compact.allSatisfy { $0 == first }
    }

    private static func isBlockquoteLine(_ line: String) -> Bool {
        stripLeadingSpaces(line, max: 3).first == ">"
    }

    private static func stripBlockquoteMarker(_ line: String) -> String {
        let trimmed = stripLeadingSpaces(line, max: 3)
        guard trimmed.first == ">" else { return line }
        var rest = trimmed.dropFirst()
        if rest.first == " " { rest = rest.dropFirst() }
        return String(rest)
    }

    private static func consumeIndentedCode(lines: [String], from start: Int) -> (String, Int) {
        var body: [String] = []
        var index = start
        while index < lines.count {
            let line = lines[index]
            if isBlank(line) {
                body.append("")
                index += 1
                continue
            }
            guard indentWidth(line) >= 4 else { break }
            body.append(stripLeadingSpaces(line, max: 4))
            index += 1
        }
        while body.last?.isEmpty == true { body.removeLast() }
        return (body.joined(separator: "\n"), index)
    }

    // MARK: 列表

    private struct ListMarker {
        let ordered: Bool
        let start: Int
        let indent: Int
        let contentColumn: Int
        let content: String
    }

    private static func listMarker(_ line: String, requireShallow: Bool) -> ListMarker? {
        let indent = indentWidth(line)
        if requireShallow && indent > 3 { return nil }
        var width = 0
        var index = line.startIndex
        while index < line.endIndex {
            let char = line[index]
            if char == " " {
                width += 1
            } else if char == "\t" {
                width += 4
            } else {
                break
            }
            index = line.index(after: index)
        }
        guard index < line.endIndex else { return nil }
        let first = line[index]
        if first == "-" || first == "*" || first == "+" {
            let after = line.index(after: index)
            guard after < line.endIndex, line[after] == " " || line[after] == "\t" else { return nil }
            let contentStart = skipSpaces(line, from: after)
            let contentColumn = width + 1 + spacesBetween(line, after, contentStart)
            return ListMarker(
                ordered: false, start: 1, indent: width, contentColumn: contentColumn,
                content: String(line[contentStart...]))
        }
        guard first.isNumber else { return nil }
        var digits = ""
        var cursor = index
        while cursor < line.endIndex, line[cursor].isNumber, digits.count < 9 {
            digits.append(line[cursor])
            cursor = line.index(after: cursor)
        }
        guard cursor < line.endIndex, line[cursor] == "." || line[cursor] == ")" else { return nil }
        let afterDelimiter = line.index(after: cursor)
        guard afterDelimiter < line.endIndex, line[afterDelimiter] == " " || line[afterDelimiter] == "\t" else {
            return nil
        }
        let contentStart = skipSpaces(line, from: afterDelimiter)
        let markerLength = line.distance(from: index, to: afterDelimiter)
        let contentColumn = width + markerLength + spacesBetween(line, afterDelimiter, contentStart)
        return ListMarker(
            ordered: true, start: Int(digits) ?? 1, indent: width, contentColumn: contentColumn,
            content: String(line[contentStart...]))
    }

    private static func skipSpaces(_ line: String, from start: String.Index) -> String.Index {
        var cursor = start
        while cursor < line.endIndex, line[cursor] == " " || line[cursor] == "\t" {
            cursor = line.index(after: cursor)
        }
        return cursor
    }

    private static func spacesBetween(_ line: String, _ start: String.Index, _ end: String.Index) -> Int {
        var width = 0
        var cursor = start
        while cursor < end {
            width += line[cursor] == "\t" ? 4 : 1
            cursor = line.index(after: cursor)
        }
        return width
    }

    private static func consumeList(lines: [String], from start: Int, depth: Int) -> ([[V2exMarkdownBlock]], Int) {
        guard let firstMarker = listMarker(lines[start], requireShallow: true) else { return ([], start) }
        let baseIndent = firstMarker.indent
        let ordered = firstMarker.ordered
        var items: [[V2exMarkdownBlock]] = []
        var currentLines: [String] = []
        var currentColumn = firstMarker.contentColumn
        var index = start

        func finishItem() {
            guard !currentLines.isEmpty || !items.isEmpty else { return }
            items.append(parseBlocks(lines: currentLines, depth: depth + 1))
            currentLines = []
        }

        while index < lines.count {
            let line = lines[index]
            if isBlank(line) {
                // 空行后面如果还是这一层列表或它的续行，就继续；否则列表在这里结束。
                var lookahead = index + 1
                while lookahead < lines.count, isBlank(lines[lookahead]) { lookahead += 1 }
                guard lookahead < lines.count else { break }
                let next = lines[lookahead]
                let nextMarker = listMarker(next, requireShallow: false)
                let continuesSameList =
                    (nextMarker?.ordered == ordered && (nextMarker?.indent ?? 99) <= baseIndent)
                    || indentWidth(next) > baseIndent
                if !continuesSameList { break }
                currentLines.append("")
                index += 1
                continue
            }
            if let marker = listMarker(line, requireShallow: false) {
                if marker.indent <= baseIndent, marker.ordered == ordered, marker.indent >= baseIndent {
                    finishItem()
                    currentLines = [marker.content]
                    currentColumn = marker.contentColumn
                    index += 1
                    continue
                }
                if marker.indent <= baseIndent {
                    // 同一层换成另一种列表：这一张列表结束。
                    break
                }
            }
            let indentation = indentWidth(line)
            if indentation > baseIndent {
                currentLines.append(dropUpToSpaces(line, count: currentColumn))
                index += 1
                continue
            }
            if let marker = listMarker(line, requireShallow: false), marker.ordered == ordered,
                marker.indent <= baseIndent
            {
                finishItem()
                currentLines = [marker.content]
                currentColumn = marker.contentColumn
                index += 1
                continue
            }
            break
        }
        finishItem()
        return (items, index)
    }

    // MARK: 表格

    private static func splitTableRow(_ line: String) -> [String] {
        var text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("|") { text.removeFirst() }
        if text.hasSuffix("|") && !text.hasSuffix("\\|") { text.removeLast() }
        var cells: [String] = []
        var current = ""
        var escaped = false
        for char in text {
            if escaped {
                current.append(char)
                escaped = false
            } else if char == "\\" {
                escaped = true
            } else if char == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
        }
        if escaped { current.append("\\") }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func tableAlignments(_ line: String) -> [V2exMarkdownAlign]? {
        guard line.contains("|") || line.contains("-") else { return nil }
        let cells = splitTableRow(line)
        guard !cells.isEmpty else { return nil }
        var alignments: [V2exMarkdownAlign] = []
        for cell in cells {
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 1 else { return nil }
            let left = trimmed.hasPrefix(":")
            let right = trimmed.hasSuffix(":")
            var dashes = trimmed
            if left { dashes.removeFirst() }
            if right, !dashes.isEmpty { dashes.removeLast() }
            guard !dashes.isEmpty, dashes.allSatisfy({ $0 == "-" }) else { return nil }
            if left && right {
                alignments.append(.center)
            } else if right {
                alignments.append(.trailing)
            } else {
                alignments.append(.leading)
            }
        }
        return alignments
    }

    private static func tableHeader(_ lines: [String], at index: Int) -> Bool {
        guard index + 1 < lines.count, lines[index].contains("|") else { return false }
        return tableAlignments(lines[index + 1]) != nil
    }

    private static func consumeTable(lines: [String], from start: Int) -> (V2exMarkdownTable?, Int) {
        guard let alignments = tableAlignments(lines[start + 1]) else { return (nil, start) }
        var headerCells = splitTableRow(lines[start])
        var rawRows: [[String]] = []
        var index = start + 2
        while index < lines.count, !isBlank(lines[index]), lines[index].contains("|") {
            rawRows.append(splitTableRow(lines[index]))
            index += 1
        }
        let columns = max(headerCells.count, max(alignments.count, rawRows.map(\.count).max() ?? 0))
        guard columns > 0 else { return (nil, start) }
        var aligns = alignments
        while aligns.count < columns { aligns.append(.leading) }
        while headerCells.count < columns { headerCells.append("") }
        headerCells = Array(headerCells.prefix(columns))
        let header = headerCells.map { parseInline($0) }
        let rows = rawRows.map { row -> [[V2exMarkdownInline]] in
            var padded = row
            if padded.count < columns { padded += Array(repeating: "", count: columns - padded.count) }
            return padded.prefix(columns).map { parseInline($0) }
        }
        return (
            V2exMarkdownTable(header: header, rows: rows, alignments: Array(aligns.prefix(columns))), index
        )
    }

    // MARK: 行内

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "copy": "©",
        "reg": "®", "trade": "™", "hellip": "…", "mdash": "—", "ndash": "–", "lsquo": "‘", "rsquo": "’",
        "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»", "middot": "·", "bull": "•", "times": "×",
        "divide": "÷", "deg": "°", "plusmn": "±", "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓",
        "check": "✓",
    ]

    private static func isCharacter(_ code: UInt32) -> Bool {
        guard code >= 32, code <= 1_114_111, !(code >= 127 && code <= 159) else { return false }
        return !(code >= 55_296 && code <= 57_343)
    }

    private static func decodeEntity(_ chars: [Character], at start: Int) -> (String, Int)? {
        guard start < chars.count, chars[start] == "&" else { return nil }
        var cursor = start + 1
        guard cursor < chars.count else { return nil }
        if chars[cursor] == "#" {
            cursor += 1
            guard cursor < chars.count else { return nil }
            let isHex = chars[cursor] == "x" || chars[cursor] == "X"
            if isHex { cursor += 1 }
            let digitsStart = cursor
            if isHex {
                while cursor < chars.count, chars[cursor].isHexDigit, cursor - digitsStart < 6 { cursor += 1 }
            } else {
                while cursor < chars.count, chars[cursor].isNumber, cursor - digitsStart < 7 { cursor += 1 }
            }
            guard cursor < chars.count, chars[cursor] == ";", cursor > digitsStart else { return nil }
            let digits = String(chars[digitsStart..<cursor])
            let code = isHex ? UInt32(digits, radix: 16) : UInt32(digits)
            guard let code, isCharacter(code), let scalar = UnicodeScalar(code) else { return nil }
            return (String(scalar), cursor + 1)
        }
        let nameStart = cursor
        while cursor < chars.count, chars[cursor].isLetter || chars[cursor].isNumber, cursor - nameStart < 10 {
            cursor += 1
        }
        guard cursor < chars.count, chars[cursor] == ";", cursor > nameStart else { return nil }
        let name = String(chars[nameStart..<cursor]).lowercased()
        guard let value = namedEntities[name] else { return nil }
        return (value, cursor + 1)
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let chars = Array(text)
        var result = ""
        var index = 0
        while index < chars.count {
            if chars[index] == "&", let (decoded, next) = decodeEntity(chars, at: index) {
                result.append(decoded)
                index = next
            } else {
                result.append(chars[index])
                index += 1
            }
        }
        return result
    }

    private static let escapable = Set("\\`*_{}[]()#+-.!|>~<\"'")

    static func parseInline(_ source: String, depth: Int = 0) -> [V2exMarkdownInline] {
        guard !source.isEmpty else { return [] }
        if depth > maxInlineDepth { return [.text(decodeEntities(source))] }
        let chars = Array(source)
        var out: [V2exMarkdownInline] = []
        var buffer = ""

        func flush() {
            guard !buffer.isEmpty else { return }
            append(.text(decodeEntities(buffer)), to: &out)
            buffer = ""
        }

        var i = 0
        while i < chars.count {
            let char = chars[i]
            if char == "\\", i + 1 < chars.count {
                let next = chars[i + 1]
                if next == "\n" {
                    flush()
                    append(.lineBreak, to: &out)
                    i += 2
                    continue
                }
                if escapable.contains(next) {
                    buffer.append(next)
                    i += 2
                    continue
                }
            }
            if char == "`" {
                let run = backtickRun(chars, from: i)
                if let end = findBacktickClose(chars, from: i + run, length: run) {
                    flush()
                    var code = String(chars[(i + run)..<end]).replacingOccurrences(of: "\n", with: " ")
                    if code.count >= 2, code.first == " ", code.last == " ", code.contains(where: { $0 != " " }) {
                        code.removeFirst()
                        code.removeLast()
                    }
                    append(.code(code), to: &out)
                    i = end + run
                    continue
                }
                buffer.append(String(repeating: "`", count: run))
                i += run
                continue
            }
            if char == "!", i + 1 < chars.count, chars[i + 1] == "[",
                let parsed = parseLinkLike(chars, openBracket: i + 1, depth: depth)
            {
                flush()
                let alt = parsed.label
                append(.image(url: parsed.href, alt: alt), to: &out)
                i = parsed.next
                continue
            }
            if char == "[", let parsed = parseLinkLike(chars, openBracket: i, depth: depth) {
                flush()
                let inner = parseInline(parsed.label, depth: depth + 1)
                if let url = V2exImageURL.safeLink(parsed.href) {
                    append(.link(inner, href: url.absoluteString), to: &out)
                } else {
                    for inline in inner { append(inline, to: &out) }
                }
                i = parsed.next
                continue
            }
            if char == "<", let parsed = parseAngleLink(chars, from: i) {
                flush()
                append(.link([.text(parsed.label)], href: parsed.href), to: &out)
                i = parsed.next
                continue
            }
            if char == "*" || char == "_" {
                if i + 1 < chars.count, chars[i + 1] == char {
                    if let end = findDelimiterClose(chars, from: i + 2, delimiter: String([char, char])),
                        end > i + 2
                    {
                        let inner = String(chars[(i + 2)..<end])
                        flush()
                        append(.strong(parseInline(inner, depth: depth + 1)), to: &out)
                        i = end + 2
                        continue
                    }
                }
                let previousIsWord = i > 0 && (chars[i - 1].isLetter || chars[i - 1].isNumber)
                if char == "*" || !previousIsWord {
                    if let end = findDelimiterClose(chars, from: i + 1, delimiter: String(char)), end > i + 1,
                        let inner = validEmphasisInner(chars, start: i + 1, end: end)
                    {
                        flush()
                        append(.emphasis(parseInline(inner, depth: depth + 1)), to: &out)
                        i = end + 1
                        continue
                    }
                }
            }
            if char == "~", i + 1 < chars.count, chars[i + 1] == "~" {
                if let end = findDelimiterClose(chars, from: i + 2, delimiter: "~~"), end > i + 2 {
                    let inner = String(chars[(i + 2)..<end])
                    flush()
                    append(.strikethrough(parseInline(inner, depth: depth + 1)), to: &out)
                    i = end + 2
                    continue
                }
            }
            if char == "h", let url = bareURL(chars, from: i) {
                flush()
                append(.link([.text(String(chars[i..<url.next]))], href: url.href), to: &out)
                i = url.next
                continue
            }
            buffer.append(char)
            i += 1
        }
        flush()
        return out
    }

    private static func append(_ inline: V2exMarkdownInline, to out: inout [V2exMarkdownInline]) {
        if case .text(let addition) = inline, addition.isEmpty { return }
        if case .text(let addition) = inline, case .text(let previous) = out.last {
            out[out.count - 1] = .text(previous + addition)
            return
        }
        out.append(inline)
    }

    private static func backtickRun(_ chars: [Character], from start: Int) -> Int {
        var count = 0
        var index = start
        while index < chars.count, chars[index] == "`" {
            count += 1
            index += 1
        }
        return count
    }

    private static func findBacktickClose(_ chars: [Character], from start: Int, length: Int) -> Int? {
        var index = start
        while index < chars.count {
            if chars[index] == "`" {
                let run = backtickRun(chars, from: index)
                if run == length { return index }
                index += run
            } else {
                index += 1
            }
        }
        return nil
    }

    private static func findDelimiterClose(_ chars: [Character], from start: Int, delimiter: String) -> Int? {
        let needle = Array(delimiter)
        guard !needle.isEmpty else { return nil }
        var index = start
        while index + needle.count <= chars.count {
            if chars[index] == "\\" {
                index += 2
                continue
            }
            var matched = true
            for offset in 0..<needle.count where chars[index + offset] != needle[offset] {
                matched = false
                break
            }
            if matched { return index }
            index += 1
        }
        return nil
    }

    private static func validEmphasisInner(_ chars: [Character], start: Int, end: Int) -> String? {
        guard start < end else { return nil }
        let inner = String(chars[start..<end])
        guard let first = inner.first, let last = inner.last, !first.isWhitespace, !last.isWhitespace else {
            return nil
        }
        return inner
    }

    private static func parseLinkLike(_ chars: [Character], openBracket: Int, depth: Int) -> (
        label: String, href: String, next: Int
    )? {
        var cursor = openBracket + 1
        var level = 1
        let labelStart = cursor
        while cursor < chars.count {
            let char = chars[cursor]
            if char == "\\", cursor + 1 < chars.count {
                cursor += 2
                continue
            }
            if char == "[" {
                level += 1
            } else if char == "]" {
                level -= 1
                if level == 0 { break }
            } else if char == "\n" {
                return nil
            }
            cursor += 1
        }
        guard level == 0, cursor + 1 < chars.count, chars[cursor + 1] == "(" else { return nil }
        let label = String(chars[labelStart..<cursor]).replacingOccurrences(of: "\n", with: " ")
        guard let destination = parseDestination(chars, from: cursor + 2) else { return nil }
        return (label, decodeEntities(unescapeMarkdown(destination.href)), destination.next)
    }

    private static func parseDestination(_ chars: [Character], from start: Int) -> (href: String, next: Int)? {
        var cursor = start
        while cursor < chars.count, chars[cursor] == " " || chars[cursor] == "\t" { cursor += 1 }
        var href = ""
        if cursor < chars.count, chars[cursor] == "<" {
            cursor += 1
            while cursor < chars.count, chars[cursor] != ">" {
                if chars[cursor] == "\n" { return nil }
                href.append(chars[cursor])
                cursor += 1
            }
            guard cursor < chars.count, chars[cursor] == ">" else { return nil }
            cursor += 1
        } else {
            var parenDepth = 0
            while cursor < chars.count {
                let char = chars[cursor]
                if char == "\\", cursor + 1 < chars.count {
                    href.append(char)
                    href.append(chars[cursor + 1])
                    cursor += 2
                    continue
                }
                if char.isWhitespace { break }
                if char == "(" {
                    parenDepth += 1
                } else if char == ")" {
                    if parenDepth == 0 { break }
                    parenDepth -= 1
                }
                href.append(char)
                cursor += 1
            }
        }
        while cursor < chars.count, chars[cursor].isWhitespace { cursor += 1 }
        if cursor < chars.count, chars[cursor] == "\"" || chars[cursor] == "'" || chars[cursor] == "(" {
            let opener = chars[cursor]
            let closer: Character = opener == "(" ? ")" : opener
            cursor += 1
            while cursor < chars.count, chars[cursor] != closer {
                if chars[cursor] == "\n" { return nil }
                cursor += 1
            }
            guard cursor < chars.count else { return nil }
            cursor += 1
            while cursor < chars.count, chars[cursor].isWhitespace { cursor += 1 }
        }
        guard cursor < chars.count, chars[cursor] == ")" else { return nil }
        return (href, cursor + 1)
    }

    private static func unescapeMarkdown(_ text: String) -> String {
        var result = ""
        let chars = Array(text)
        var index = 0
        while index < chars.count {
            if chars[index] == "\\", index + 1 < chars.count, escapable.contains(chars[index + 1]) {
                result.append(chars[index + 1])
                index += 2
            } else {
                result.append(chars[index])
                index += 1
            }
        }
        return result
    }

    private static func parseAngleLink(_ chars: [Character], from start: Int) -> (
        label: String, href: String, next: Int
    )? {
        var cursor = start + 1
        var content = ""
        while cursor < chars.count, chars[cursor] != ">" {
            if chars[cursor] == "\n" || chars[cursor] == "<" || chars[cursor] == " " { return nil }
            content.append(chars[cursor])
            cursor += 1
        }
        guard cursor < chars.count, chars[cursor] == ">" else { return nil }
        let lowered = content.lowercased()
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") || lowered.hasPrefix("mailto:") {
            guard let url = V2exImageURL.safeLink(content) else { return nil }
            return (content, url.absoluteString, cursor + 1)
        }
        if content.contains("@"), !content.hasPrefix("@"), let url = V2exImageURL.safeLink("mailto:\(content)") {
            return (content, url.absoluteString, cursor + 1)
        }
        return nil
    }

    private static func bareURL(_ chars: [Character], from start: Int) -> (href: String, next: Int)? {
        let tail = String(chars[start..<min(start + 8, chars.count)]).lowercased()
        let schemeLength: Int
        if tail.hasPrefix("https://") {
            schemeLength = 8
        } else if tail.hasPrefix("http://") {
            schemeLength = 7
        } else {
            return nil
        }
        if start > 0 {
            let previous = chars[start - 1]
            if previous.isLetter || previous.isNumber || previous == "/" { return nil }
        }
        var cursor = start + schemeLength
        while cursor < chars.count {
            let char = chars[cursor]
            if char.isWhitespace || char == "<" || char == ">" || char == "\"" { break }
            if char.unicodeScalars.contains(where: { $0.value > 127 }) { break }
            cursor += 1
        }
        // 去掉句末的标点与不成对的右括号，和常见 Markdown 自动链接一致。
        while cursor > start + schemeLength {
            let last = chars[cursor - 1]
            if ".,:;!?*_~'".contains(last) {
                cursor -= 1
                continue
            }
            if last == ")" {
                let segment = String(chars[start..<cursor])
                if segment.filter({ $0 == "(" }).count < segment.filter({ $0 == ")" }).count {
                    cursor -= 1
                    continue
                }
            }
            break
        }
        let raw = String(chars[start..<cursor])
        guard cursor > start + schemeLength, let url = V2exImageURL.safeLink(raw) else { return nil }
        return (url.absoluteString, cursor)
    }
}
