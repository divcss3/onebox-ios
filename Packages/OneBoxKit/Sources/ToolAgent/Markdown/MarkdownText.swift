import OneBoxDesign
import SwiftUI

/// MarkdownText 把一串行内元素排成一个 `AttributedString`，由 `Text` 一次画出：
/// 粗体、斜体、删除线、行内代码与链接都是这段文字上的属性，换行时它们不会被拆散。
enum MarkdownText {
    static func attributed(_ inlines: [MarkdownInline]) -> AttributedString {
        var result = AttributedString()
        append(inlines, style: Style(), to: &result)
        return result
    }

    /// Style 是一路往下传的样式：粗体里的斜体、链接里的粗体，都是几种样式叠在同一段文字上。
    private struct Style {
        var intent: InlinePresentationIntent = []
        var strikethrough = false
        var link: URL?
    }

    private static func append(_ inlines: [MarkdownInline], style: Style, to result: inout AttributedString) {
        for inline in inlines {
            switch inline {
            case .text(let text):
                result.append(run(text, style))
            case .code(let code):
                result.append(codeRun(code, style))
            case .strong(let inner):
                var nested = style
                nested.intent.insert(.stronglyEmphasized)
                append(inner, style: nested, to: &result)
            case .emphasis(let inner):
                var nested = style
                nested.intent.insert(.emphasized)
                append(inner, style: nested, to: &result)
            case .strikethrough(let inner):
                var nested = style
                nested.strikethrough = true
                append(inner, style: nested, to: &result)
            case .link(let inner, let url):
                var nested = style
                nested.link = url
                append(inner, style: nested, to: &result)
            case .lineBreak:
                result.append(run("\n", style))
            }
        }
    }

    private static func run(_ text: String, _ style: Style) -> AttributedString {
        var run = AttributedString(text)
        if !style.intent.isEmpty { run.inlinePresentationIntent = style.intent }
        if style.strikethrough { run.strikethroughStyle = .single }
        if let link = style.link {
            run.link = link
            run.foregroundColor = Token.link
            run.underlineStyle = .single
        }
        return run
    }

    /// 行内代码：等宽字体加一层淡淡的底。字体显式写出来，粗体与斜体里的代码才不会丢掉等宽。
    private static func codeRun(_ code: String, _ style: Style) -> AttributedString {
        var span = run(code, style)
        var font = Font.subheadline.monospaced()
        if style.intent.contains(.stronglyEmphasized) { font = font.bold() }
        if style.intent.contains(.emphasized) { font = font.italic() }
        span.font = font
        span.backgroundColor = Token.shade.opacity(0.06)
        return span
    }
}
