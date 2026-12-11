import Foundation
import SwiftUI
import Testing

@testable import ToolAgent

struct MarkdownTextTests {
    private let address = URL(string: "https://example.com/a")!

    private func attributed(_ inlines: [MarkdownInline]) -> AttributedString {
        MarkdownText.attributed(inlines)
    }

    @Test("没有样式的文字就是一段没有属性的文字")
    func plainText() {
        let result = attributed([.text("你好 "), .text("world")])
        #expect(String(result.characters) == "你好 world")
        #expect(result.runs.allSatisfy { $0.inlinePresentationIntent == nil && $0.link == nil })
    }

    @Test("粗体与斜体是文字上的强调属性，叠在一起时两个都在")
    func emphasisStacks() {
        let result = attributed([.strong([.text("粗"), .emphasis([.text("粗斜")])])])
        #expect(String(result.characters) == "粗粗斜")
        let intents = result.runs.map(\.inlinePresentationIntent)
        #expect(intents == [.stronglyEmphasized, [.stronglyEmphasized, .emphasized]])
    }

    @Test("删除线是一道穿过文字的线")
    func strikethrough() {
        let result = attributed([.text("前"), .strikethrough([.text("划掉")]), .text("后")])
        let struck = result.runs.filter { $0.strikethroughStyle == .single }.map { String(result[$0.range].characters) }
        #expect(struck == ["划掉"])
    }

    @Test("链接带地址，并用链接色加下划线，不只靠颜色区分")
    func link() {
        let result = attributed([.text("看"), .link([.strong([.text("这里")])], address)])
        let linked = result.runs.first { $0.link != nil }
        #expect(linked?.link == address)
        #expect(linked?.underlineStyle == .single)
        #expect(linked?.foregroundColor != nil)
        #expect(linked.map { String(result[$0.range].characters) } == "这里")
        #expect(linked?.inlinePresentationIntent == .stronglyEmphasized)
    }

    @Test("行内代码有等宽字体与底色，在粗体里也一样")
    func code() {
        let result = attributed([.strong([.code("let x = 1")])])
        let run = result.runs.first
        #expect(run?.font != nil)
        #expect(run?.backgroundColor != nil)
        #expect(String(result.characters) == "let x = 1")
    }

    @Test("强制换行就是一个换行符")
    func lineBreak() {
        let result = attributed([.text("上"), .lineBreak, .text("下")])
        #expect(String(result.characters) == "上\n下")
    }

    @Test("空的一串得到空的文字")
    func empty() {
        #expect(attributed([]).characters.isEmpty)
    }
}
