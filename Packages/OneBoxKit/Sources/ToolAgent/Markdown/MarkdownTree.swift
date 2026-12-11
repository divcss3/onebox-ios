import Foundation

/// MarkdownInline 是一段文字里的行内元素，对照 Web `markdown.ts` 的白名单：只有这几样。
///
/// 内容来自模型，而模型读到的是服务器上的文件和网页，它写出什么都不能信。所以这棵树里没有图片（地址能把读到的机密拼进查询串发出去）、
/// 没有原始 HTML（解析时就变成了文字），链接只带校验过的 https 地址：界面层就算想画出一个会联网的东西，也没有数据可用。
enum MarkdownInline: Equatable, Sendable {
    case text(String)
    case code(String)
    case strong([MarkdownInline])
    case emphasis([MarkdownInline])
    case strikethrough([MarkdownInline])
    case link([MarkdownInline], URL)
    case lineBreak
}

/// MarkdownTable 是一张表：每一格是一串行内元素，每一行都补满到同样的列数。
struct MarkdownTable: Equatable, Sendable {
    enum Alignment: Equatable, Sendable {
        case leading
        case center
        case trailing
    }

    var alignments: [Alignment]
    var header: [[MarkdownInline]]
    var rows: [[[MarkdownInline]]]
}

/// MarkdownBlock 是一个块级元素。
indirect enum MarkdownBlock: Equatable, Sendable {
    case paragraph([MarkdownInline])
    /// level 已夹在 1 到 6 之间。
    case heading(level: Int, [MarkdownInline])
    /// 代码块与原始的 HTML 块：原样的文字，没有语法高亮。
    case code(String)
    case quote([MarkdownBlock])
    /// start 是有序列表的起始号码（`3. 三` 的 3，它有意义，不能丢），无序列表是 nil；
    /// 任务列表的勾选框已经换成了条目开头的 `☑ ` 与 `☐ `，不会出现看起来能点的控件。
    case list(start: Int?, items: [[MarkdownBlock]])
    case table(MarkdownTable)
    case rule
}

extension MarkdownInline {
    /// plainText 是去掉所有样式后的文字：给无障碍标签与测试用。
    var plainText: String {
        switch self {
        case .text(let text), .code(let text): text
        case .strong(let inner), .emphasis(let inner), .strikethrough(let inner), .link(let inner, _):
            inner.plainText
        case .lineBreak: "\n"
        }
    }
}

extension [MarkdownInline] {
    var plainText: String { map(\.plainText).joined() }
}
