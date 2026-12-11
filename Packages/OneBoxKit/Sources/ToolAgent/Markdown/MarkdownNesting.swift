import Foundation

/// MarkdownNesting 在把原文交给 swift-markdown 之前，估一下它最深会嵌套几层。
///
/// 为什么要估：swift-markdown 把 cmark 的结果转成 Swift 的树是递归的，每一层的栈帧还很大，释放时也是一层层递归。
/// 实测在 512 KB 的栈上，约 60 层引用或列表、80 层强调、2000 层图片就会栈溢出，iOS 主线程也只有 1 MB；溢出就是应用崩溃。
/// 内容来自模型，而模型读到的是服务器上的文件和网页：一段刻意写成几百层 `>` 或 `*a ` 的文字，
/// 就能让每次打开这个会话的人都闪退。所以解析之前先估，估出来太深就整条当纯文本。
///
/// 估算只做一遍线性扫描，且宁可高估：真实文字的嵌套（引用、列表、强调）远到不了上限。
/// 围栏代码块里的行不算：那里的 `>`、缩进与星号都只是代码，不会嵌套。
/// 它不是 CommonMark 的完整实现：强调的配对按"开了就关"的常规情形估，刻意错开长度、专门去钻"三的倍数"规则的写法不在防范之内。
enum MarkdownNesting {
    /// budget 是放行的预算，各种嵌套按它们吃栈的程度折算：一层块 5、一个还没闭合的强调符号 3、一层图片 1。
    /// 折算下来单看块最多 16 层、单看强调最多 26 个符号，各占实测崩溃层数的三分之一左右，混在一起也不会超过。
    static let budget = 80
    static let blockWeight = 5
    static let emphasisWeight = 3
    static let imageWeight = 1

    /// isSafe 回答这段原文能不能放心交给 swift-markdown。
    static func isSafe(_ source: String) -> Bool {
        var scan = Scan(bytes: Array(source.utf8))
        return scan.run()
    }
}

private enum Byte {
    static let space: UInt8 = 0x20
    static let tab: UInt8 = 0x09
    static let lineFeed: UInt8 = 0x0A
    static let carriageReturn: UInt8 = 0x0D
    static let backslash: UInt8 = 0x5C
    static let backtick: UInt8 = 0x60
    static let tilde: UInt8 = 0x7E
    static let asterisk: UInt8 = 0x2A
    static let underscore: UInt8 = 0x5F
    static let greaterThan: UInt8 = 0x3E
    static let hyphen: UInt8 = 0x2D
    static let plus: UInt8 = 0x2B
    static let dot: UInt8 = 0x2E
    static let closeParen: UInt8 = 0x29
    static let openParen: UInt8 = 0x28
    static let openBracket: UInt8 = 0x5B
    static let closeBracket: UInt8 = 0x5D
    static let bang: UInt8 = 0x21
    static let pipe: UInt8 = 0x7C
    static let hash: UInt8 = 0x23
    static let equals: UInt8 = 0x3D
    static let colon: UInt8 = 0x3A

    static func isSpace(_ byte: UInt8) -> Bool {
        byte == space || byte == tab || byte == lineFeed || byte == carriageReturn
    }

    static func isDigit(_ byte: UInt8) -> Bool { byte >= 0x30 && byte <= 0x39 }
}

/// Neighbour 是强调符号旁边那个字符的归类，CommonMark 判断"能不能开、能不能关"只看这三类。
private enum Neighbour {
    case space
    case punctuation
    case other

    /// 行首与行尾按空白算；标点与符号按 Unicode 的类别认（全角的冒号、句号也是标点：`**粗体**：说明` 的后一组星号才关得上）。
    init(_ scalar: Unicode.Scalar?) {
        guard let scalar else {
            self = .space
            return
        }
        if scalar.properties.isWhitespace {
            self = .space
            return
        }
        switch scalar.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
            .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
            self = .punctuation
        default:
            self = .other
        }
    }
}

/// Scan 逐行扫描，状态都在这里：当前的围栏、见过的最大块层数、还没闭合的强调与图片。
private struct Scan {
    let bytes: [UInt8]

    /// fence 是正在读的围栏代码块：围栏字符与开头的长度，结尾的围栏不能比它短。
    private var fence: (character: UInt8, length: Int)?
    /// widest 是到目前为止见过的最大块层数。续接的容器不会比前面开着的更多，所以它给"缩进能续接几层"封了顶。
    private var widest = 0
    /// emphasis 与 images 是当前段落里还没闭合的强调符号与图片的个数（空行、新列表项、标题处清零）。
    private var emphasis = 0
    private var images = 0

    private static let maxCodeSpan = 4096

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func run() -> Bool {
        var start = 0
        while start <= bytes.count {
            var end = start
            while end < bytes.count, bytes[end] != Byte.lineFeed { end += 1 }
            if !line(start..<end) { return false }
            start = end + 1
        }
        return true
    }

    private func cost(blocks: Int) -> Int {
        blocks * MarkdownNesting.blockWeight + emphasis * MarkdownNesting.emphasisWeight
            + images * MarkdownNesting.imageWeight
    }

    /// line 处理一行，返回 false 表示已经估出太深。
    private mutating func line(_ range: Range<Int>) -> Bool {
        let prefix = containerPrefix(range)
        let content = prefix.contentStart..<range.upperBound

        if let open = fence {
            if closesFence(content, open: open) { fence = nil }
            return true
        }
        if let opened = opensFence(content) {
            fence = opened
            resetInline()
            return true
        }

        // 续接的容器不会比前面开着的更多，也不会比缩进撑得起的更多（每层列表至少缩进 2 列）；新开的容器每个标记至多一层。
        let depth = prefix.markers + min(widest, prefix.columns / 2)
        widest = max(widest, depth)
        if cost(blocks: depth) > MarkdownNesting.budget { return false }

        guard let first = content.first(where: { !Byte.isSpace(bytes[$0]) }) else {
            resetInline()
            return true
        }
        if prefix.startsListItem || bytes[first] == Byte.hash || isRule(content) || isTableDelimiter(content) {
            resetInline()
        }
        return scanInline(content, blocks: depth, isTableRow: bytes[first] == Byte.pipe)
    }

    // MARK: 容器的前缀

    private struct Prefix {
        /// markers 是这一行开头的引用符号与列表标记的个数，每个至多开一层容器。
        var markers = 0
        /// columns 是前缀里的空白列数（制表符按 4 列），夹在标记之间的也算，所以只会高估。
        var columns = 0
        var startsListItem = false
        var contentStart: Int
    }

    private func containerPrefix(_ range: Range<Int>) -> Prefix {
        var prefix = Prefix(contentStart: range.lowerBound)
        var index = range.lowerBound
        while true {
            while index < range.upperBound, bytes[index] == Byte.space || bytes[index] == Byte.tab {
                prefix.columns += bytes[index] == Byte.tab ? 4 : 1
                index += 1
            }
            guard index < range.upperBound else { break }
            let byte = bytes[index]
            if byte == Byte.greaterThan {
                prefix.markers += 1
                index += 1
            } else if byte == Byte.hyphen || byte == Byte.asterisk || byte == Byte.plus, endsMarker(index + 1, range) {
                prefix.markers += 1
                prefix.startsListItem = true
                index += 1
            } else if Byte.isDigit(byte), let end = orderedMarkerEnd(index, range) {
                prefix.markers += 1
                prefix.startsListItem = true
                index = end
            } else {
                break
            }
        }
        prefix.contentStart = index
        return prefix
    }

    /// endsMarker 判断列表标记后面是空白或行尾：`**粗体**` 的第一个星号后面是星号，不是列表标记。
    private func endsMarker(_ index: Int, _ range: Range<Int>) -> Bool {
        index >= range.upperBound || bytes[index] == Byte.space || bytes[index] == Byte.tab
    }

    /// orderedMarkerEnd 认 `1.` 与 `1)`（至多 9 位数字），返回标记之后的位置。
    private func orderedMarkerEnd(_ start: Int, _ range: Range<Int>) -> Int? {
        var index = start
        while index < range.upperBound, Byte.isDigit(bytes[index]), index - start < 9 { index += 1 }
        guard index < range.upperBound, bytes[index] == Byte.dot || bytes[index] == Byte.closeParen,
            endsMarker(index + 1, range)
        else { return nil }
        return index + 1
    }

    // MARK: 围栏

    /// opensFence 认出围栏代码块的开头：三个以上的反引号或波浪线；反引号围栏的信息串里不能再有反引号，否则它是行内代码。
    private func opensFence(_ content: Range<Int>) -> (character: UInt8, length: Int)? {
        guard let first = content.first(where: { !Byte.isSpace(bytes[$0]) }) else { return nil }
        let character = bytes[first]
        guard character == Byte.backtick || character == Byte.tilde else { return nil }
        var index = first
        while index < content.upperBound, bytes[index] == character { index += 1 }
        let length = index - first
        guard length >= 3 else { return nil }
        if character == Byte.backtick, bytes[index..<content.upperBound].contains(Byte.backtick) { return nil }
        return (character, length)
    }

    private func closesFence(_ content: Range<Int>, open: (character: UInt8, length: Int)) -> Bool {
        guard let first = content.first(where: { !Byte.isSpace(bytes[$0]) }), bytes[first] == open.character else {
            return false
        }
        var index = first
        while index < content.upperBound, bytes[index] == open.character { index += 1 }
        guard index - first >= open.length else { return false }
        return bytes[index..<content.upperBound].allSatisfy(Byte.isSpace)
    }

    // MARK: 行内

    private mutating func resetInline() {
        emphasis = 0
        images = 0
    }

    /// isRule 与 isTableDelimiter 认出结束一个段落的行：分隔线、表格的分隔行与 setext 标题的下划线。
    private func isRule(_ content: Range<Int>) -> Bool {
        let marks = content.map { bytes[$0] }.filter { !Byte.isSpace($0) }
        guard marks.count >= 3, let mark = marks.first,
            mark == Byte.hyphen || mark == Byte.asterisk || mark == Byte.underscore || mark == Byte.equals
        else { return false }
        return marks.allSatisfy { $0 == mark }
    }

    private func isTableDelimiter(_ content: Range<Int>) -> Bool {
        let marks = content.map { bytes[$0] }
        return marks.contains(Byte.pipe)
            && marks.allSatisfy { $0 == Byte.pipe || $0 == Byte.hyphen || $0 == Byte.colon || Byte.isSpace($0) }
    }

    /// scanInline 数一行里还没闭合的强调与图片：嵌套靠的是一串开着、迟迟不关的开头，`**粗体**` 这样开了就关的不累积。
    /// 返回 false 表示块层数加上它们已经超过预算。
    private mutating func scanInline(_ content: Range<Int>, blocks: Int, isTableRow: Bool) -> Bool {
        var index = content.lowerBound
        while index < content.upperBound {
            let byte = bytes[index]
            switch byte {
            case Byte.backslash:
                index += 2
            case Byte.backtick:
                index = afterCodeSpan(at: index, content)
            case Byte.asterisk, Byte.underscore, Byte.tilde:
                index = delimiterRun(at: index, content)
            case Byte.bang where index + 1 < content.upperBound && bytes[index + 1] == Byte.openBracket:
                images += 1
                index += 2
            case Byte.closeBracket where index + 1 < content.upperBound && bytes[index + 1] == Byte.openParen:
                images = max(0, images - 1)
                index += 2
            case Byte.pipe where isTableRow:
                // 表格的每一格各自是一段行内内容。
                resetInline()
                index += 1
            default:
                index += 1
            }
            if cost(blocks: blocks) > MarkdownNesting.budget { return false }
        }
        return true
    }

    /// afterCodeSpan 跳过一对等长的反引号之间的内容（那里面的星号不是强调）；找不到配对就只跳过这几个反引号。
    /// 只往后找 `maxCodeSpan` 个字节：一长串长短各异、互不配对的反引号会让每一串都扫到行尾，扫描量变成平方；
    /// 超出这个距离的当成没有配对，其间的星号照常数，只会高估。
    private func afterCodeSpan(at start: Int, _ content: Range<Int>) -> Int {
        var length = 0
        while start + length < content.upperBound, bytes[start + length] == Byte.backtick { length += 1 }
        var index = start + length
        let limit = min(content.upperBound, index + Self.maxCodeSpan)
        while index < limit {
            if bytes[index] == Byte.backtick {
                var run = 0
                while index + run < content.upperBound, bytes[index + run] == Byte.backtick { run += 1 }
                if run == length { return index + run }
                index += run
            } else {
                index += 1
            }
        }
        return start + length
    }

    /// delimiterRun 按 CommonMark 的"左侧、右侧夹击"规则判断一串 `*`、`_`、`~` 是只能开、只能关、两可还是都不行：
    /// 只能开的累加，只能关的扣减，都不行的（两边是空白，或下划线嵌在词中间）不动；
    /// 两可的有开着的就当成关它，没有就当成开，与 cmark 配对的常规结果一致。
    private mutating func delimiterRun(at start: Int, _ content: Range<Int>) -> Int {
        let character = bytes[start]
        var end = start
        while end < content.upperBound, bytes[end] == character { end += 1 }
        let before = Neighbour(scalar(before: start, lowerBound: content.lowerBound))
        let after = Neighbour(scalar(at: end, upperBound: content.upperBound))

        let leftFlanking = after != .space && (after != .punctuation || before != .other)
        let rightFlanking = before != .space && (before != .punctuation || after != .other)
        var canOpen = leftFlanking
        var canClose = rightFlanking
        if character == Byte.underscore {
            canOpen = leftFlanking && (!rightFlanking || before == .punctuation)
            canClose = rightFlanking && (!leftFlanking || after == .punctuation)
        }

        let length = end - start
        if canOpen && canClose {
            if emphasis > 0 {
                emphasis = max(0, emphasis - length)
            } else {
                emphasis += length
            }
        } else if canOpen {
            emphasis += length
        } else if canClose {
            emphasis = max(0, emphasis - length)
        }
        return end
    }

    // MARK: UTF-8 解码

    /// scalar(at:) 取 index 处开始的那个 Unicode 标量；已经到头就是 nil。
    private func scalar(at index: Int, upperBound: Int) -> Unicode.Scalar? {
        guard index < upperBound else { return nil }
        return decode(from: index)
    }

    /// scalar(before:) 取 index 前面紧挨着的那个标量：往回越过续字节，找到起始字节再解。
    private func scalar(before index: Int, lowerBound: Int) -> Unicode.Scalar? {
        guard index > lowerBound else { return nil }
        var lead = index - 1
        while lead > lowerBound, bytes[lead] & 0xC0 == 0x80 { lead -= 1 }
        return decode(from: lead)
    }

    private func decode(from index: Int) -> Unicode.Scalar? {
        let first = bytes[index]
        let length: Int
        var value: UInt32
        switch first {
        case 0x00..<0x80: return Unicode.Scalar(first)
        case 0xC0..<0xE0: (length, value) = (2, UInt32(first & 0x1F))
        case 0xE0..<0xF0: (length, value) = (3, UInt32(first & 0x0F))
        case 0xF0..<0xF8: (length, value) = (4, UInt32(first & 0x07))
        default: return nil
        }
        guard index + length <= bytes.count else { return nil }
        for offset in 1..<length { value = value << 6 | UInt32(bytes[index + offset] & 0x3F) }
        return Unicode.Scalar(value)
    }
}
