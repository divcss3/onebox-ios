import Foundation
import Markdown

/// MarkdownParser 把模型写的 Markdown 变成 `MarkdownBlock` 树。
///
/// 这个文件是 swift-markdown 唯一露面的地方（`scripts/ios-architecture.test.mjs` 限定只有 ToolAgent 能导入它），
/// 也不导入 SwiftUI：两边都有 `Text`、`Link`、`Image`、`Table`，同一个文件里放在一起会互相遮盖。
/// 不产生 HTML，也不经过 WebView：能出现什么元素由下面的代码写死，模型写的任何东西都只可能是文字，
/// 或经过校验的链接地址。
enum MarkdownParser {
    /// parse 解析一段原文，可以是还没写完的（流式回复）：没闭合的代码块、粗体、链接都不会出错。
    /// 嵌套深得可能让 swift-markdown 栈溢出的原文不交给它（见 `MarkdownNesting`），整条显示为一段纯文本。
    static func parse(_ source: String) -> [MarkdownBlock] {
        guard !source.isEmpty else { return [] }
        guard MarkdownNesting.isSafe(source) else { return [.paragraph([.text(source)])] }
        // 关掉"智能标点"：它会把直引号换成弯引号、`--` 换成破折号，而命令行参数与路径里到处是这些字符。
        let document = Document(parsing: source, options: [.disableSmartOpts, .disableSourcePosOpts])
        return blocks(of: document)
    }

    // MARK: 块

    private static func blocks(of parent: any Markup) -> [MarkdownBlock] {
        parent.children.map(block)
    }

    private static func block(_ markup: any Markup) -> MarkdownBlock {
        switch markup {
        case let paragraph as Paragraph:
            .paragraph(inlines(of: paragraph))
        case let heading as Heading:
            .heading(level: min(6, max(1, heading.level)), inlines(of: heading))
        case let code as CodeBlock:
            .code(withoutFinalNewline(code.code))
        case let quote as BlockQuote:
            .quote(blocks(of: quote))
        case let list as UnorderedList:
            .list(start: nil, items: list.listItems.map(listItem))
        case let list as OrderedList:
            .list(start: Int(clamping: list.startIndex), items: list.listItems.map(listItem))
        case let table as Markdown.Table:
            .table(convert(table))
        case is ThematicBreak:
            .rule
        // 块级的原始 HTML 显示成一段等宽文字：提示注入常藏在这里，显示出来用户也看得见。
        case let html as HTMLBlock:
            .code(withoutFinalNewline(html.rawHTML))
        // 解析选项里没开块指令这类扩展，走不到这里；以后升级库带来的新种类，宁可显示成文字也不要悄悄丢掉。
        default:
            .paragraph([.text(markup.format())])
        }
    }

    /// cmark 给代码块的文字总以换行结尾，那一个换行不属于代码。
    private static func withoutFinalNewline(_ text: String) -> String {
        text.hasSuffix("\n") ? String(text.dropLast()) : text
    }

    private static func listItem(_ item: ListItem) -> [MarkdownBlock] {
        var content = blocks(of: item)
        // 任务列表的勾选框换成符号，界面上就不会出现看起来能点的表单控件。
        guard let checkbox = item.checkbox else { return content }
        let mark = MarkdownInline.text(checkbox == .checked ? "☑ " : "☐ ")
        if case .paragraph(let inner)? = content.first {
            content[0] = .paragraph(mergingText([mark] + inner))
        } else {
            content.insert(.paragraph([mark]), at: 0)
        }
        return content
    }

    private static func convert(_ table: Markdown.Table) -> MarkdownTable {
        let columns = table.maxColumnCount
        let alignments = (0..<columns).map { column -> MarkdownTable.Alignment in
            guard column < table.columnAlignments.count, let alignment = table.columnAlignments[column] else {
                return .leading
            }
            switch alignment {
            case .left: return .leading
            case .center: return .center
            case .right: return .trailing
            }
        }
        // 列数以最宽的一行为准，短的行补空格，界面上的网格才对得齐。
        func padded(_ cells: [[MarkdownInline]]) -> [[MarkdownInline]] {
            cells + Array(repeating: [], count: max(0, columns - cells.count))
        }
        return MarkdownTable(
            alignments: alignments,
            header: padded(table.head.cells.map { inlines(of: $0) }),
            rows: table.body.rows.map { padded($0.cells.map { inlines(of: $0) }) })
    }

    // MARK: 行内

    /// inlines 转换一个容器里的行内内容；`insideLink` 为真时不再认裸写的网址，链接里不能再套链接。
    private static func inlines(of parent: any Markup, insideLink: Bool = false) -> [MarkdownInline] {
        let children = Array(parent.children)
        var result: [MarkdownInline] = []
        for (index, child) in children.enumerated() {
            switch child {
            case let text as Markdown.Text:
                result += insideLink ? [.text(text.string)] : MarkdownLinks.autolink(text.string)
            case let code as InlineCode:
                result.append(.code(code.code))
            case let strong as Strong:
                result.append(.strong(inlines(of: strong, insideLink: insideLink)))
            case let emphasis as Emphasis:
                result.append(.emphasis(inlines(of: emphasis, insideLink: insideLink)))
            case let strikethrough as Strikethrough:
                result.append(.strikethrough(inlines(of: strikethrough, insideLink: insideLink)))
            case let link as Markdown.Link:
                let inner = inlines(of: link, insideLink: true)
                // 地址不安全的链接只留下文字：用户仍读得到模型想说什么，只是点不出去。
                if let destination = link.destination, let url = MarkdownLinks.safeURL(destination) {
                    result.append(.link(inner, url))
                } else {
                    result += inner
                }
            // 图片不加载：它的地址可以把读到的机密拼在查询串里发出去。只留替代文字。
            case let image as Markdown.Image:
                result.append(.text(image.plainText.isEmpty ? "图片" : image.plainText))
            // 行内的原始 HTML 标签照字面显示。
            case let html as InlineHTML:
                result.append(.text(html.rawHTML))
            case is LineBreak:
                result.append(.lineBreak)
            case is SoftBreak:
                result.append(softBreak(between: index > 0 ? children[index - 1] : nil, and: children[safe: index + 1]))
            default:
                result.append(.text(child.format()))
            }
        }
        return mergingText(result)
    }

    /// mergingText 把挨着的文字并成一段：cmark 会把转义、实体与软换行切成好几个节点，界面上只需要一段；空的文字顺手丢掉。
    private static func mergingText(_ inlines: [MarkdownInline]) -> [MarkdownInline] {
        var merged: [MarkdownInline] = []
        var pending = ""
        for inline in inlines {
            if case .text(let text) = inline {
                pending += text
                continue
            }
            if !pending.isEmpty { merged.append(.text(pending)) }
            pending = ""
            merged.append(inline)
        }
        if !pending.isEmpty { merged.append(.text(pending)) }
        return merged
    }

    /// softBreak 把段落里的单个换行变成一个空格，与浏览器一致；两边都是中日韩文字时不加：
    /// 汉字之间没有词间空格，硬折行的中文被换成空格会读起来断开。
    private static func softBreak(between previous: (any Markup)?, and next: (any Markup)?) -> MarkdownInline {
        let before = (previous as? any InlineMarkup)?.plainText.last
        let after = (next as? any InlineMarkup)?.plainText.first
        if let before, let after, before.isEastAsianWide, after.isEastAsianWide { return .text("") }
        return .text(" ")
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension Character {
    /// isEastAsianWide 认中日韩的表意文字、假名、谚文与全角标点：它们之间的换行不需要空格。
    fileprivate var isEastAsianWide: Bool {
        guard let scalar = unicodeScalars.first else { return false }
        switch scalar.value {
        case 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFFEF, 0x20000...0x3FFFF:
            return true
        default:
            return false
        }
    }
}
