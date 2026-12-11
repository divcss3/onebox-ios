import Foundation
import Testing

@testable import ToolAgent

/// `MarkdownNesting` 守的是"别让一段原文把应用崩掉"：swift-markdown 递归转换，嵌套深到几十层就栈溢出（见它的注释）。
/// 它必须两头都对：真实的消息不能被误当成太深（那会让正常的回复显示成一团纯文本），刻意写深的必须拦住。
struct MarkdownNestingTests {
    private func isSafe(_ source: String) -> Bool {
        MarkdownNesting.isSafe(source)
    }

    // MARK: 拦住的

    @Test("引用、列表标记与缩进的列表：16 层放行，17 层拦")
    func stopsDeepBlocks() {
        for marker in ["> ", ">", "- ", "* ", "+ ", "1. ", "1) "] {
            #expect(isSafe(String(repeating: marker, count: 16) + "x"), "\(marker)")
            #expect(!isSafe(String(repeating: marker, count: 17) + "x"), "\(marker)")
        }
        #expect(!isSafe(String(repeating: "> - ", count: 9) + "x"))
        func chain(_ depth: Int) -> String {
            (0..<depth).map { String(repeating: "  ", count: $0) + "- x" }.joined(separator: "\n")
        }
        #expect(isSafe(chain(16)))
        #expect(!isSafe(chain(17)))
    }

    @Test("只靠缩进撑不起层数：没有前面的列表，缩进只是缩进")
    func indentationAloneDoesNotNest() {
        #expect(isSafe(String(repeating: " ", count: 200) + "缩进很深的一行"))
        #expect(isSafe("正文\n\n" + String(repeating: " ", count: 100) + "x"))
    }

    @Test("层数一行一行往上垒，也垒不过上限；中间隔着一行不缩进的续行也一样")
    func buildingUpAcrossLinesStillCounts() {
        let steps = (0..<30).map { String(repeating: "  ", count: $0) + "- x" }
        #expect(!isSafe(steps.joined(separator: "\n")))
        #expect(!isSafe(steps.joined(separator: "\n续行\n")))
    }

    @Test("同一个段落里一直不闭合的强调、加粗、删除线、下划线与图片，超过预算就拦")
    func stopsDeepInline() {
        #expect(!isSafe(String(repeating: "*a ", count: 30) + "x" + String(repeating: "*", count: 30)))
        #expect(!isSafe(String(repeating: "**a ", count: 20) + "x"))
        #expect(!isSafe(String(repeating: "~~a ", count: 20) + "x"))
        #expect(!isSafe(String(repeating: "_a ", count: 30) + "x"))
        #expect(!isSafe(String(repeating: "![a ", count: 90) + "x"))
        // 分在好几行里也是同一个段落。
        #expect(!isSafe((0..<30).map { _ in "*a" }.joined(separator: "\n")))
        #expect(!isSafe((0..<30).map { _ in "> *a" }.joined(separator: "\n")))
    }

    @Test("块与行内的层数加在一起算")
    func blockAndInlineDepthAdd() {
        #expect(!isSafe(String(repeating: "> ", count: 10) + String(repeating: "*a ", count: 11) + "x"))
        #expect(isSafe(String(repeating: "> ", count: 5) + String(repeating: "*a ", count: 5) + "x"))
    }

    // MARK: 放行的

    @Test("真实的回复：标题、粗体键值对、嵌套六层的列表、引用、表格")
    func letsRealRepliesThrough() {
        let nested = (0..<6).map { String(repeating: "    ", count: $0) + "- 第 \($0) 层" }.joined(separator: "\n")
        // 全角冒号紧跟在后一组星号后面：它也是标点，这组星号才算"关"，键值对才不会一行一行累积。
        let keyValues = (0..<60).map { "**项目 \($0)**：值 \($0)" }.joined(separator: "\n")
        let attached = (0..<60).map { "这是**重点\($0)**内容" }.joined(separator: "\n")
        let table =
            "| **名称** | **状态** |\n| --- | --- |\n" + (0..<60).map { "| **a\($0)** | `ok` |" }.joined(separator: "\n")
        let reply =
            "# 标题\n\n\(keyValues)\n\n\(attached)\n\n\(nested)\n\n> 引用里 *强调* 与 **加粗**\n>\n> > 再一层\n\n\(table)\n\n1. 一\n2. 二\n   - 子项\n"
        #expect(isSafe(reply))
    }

    @Test("围栏代码块里的缩进、星号、井号与引用符号都只是代码")
    func ignoresFencedCode() {
        let code = (0..<50).map {
            String(repeating: " ", count: 4 * $0) + "x = *p * *q > > > > > > > > > > > > > > > > > > > > > > > >"
        }
        #expect(isSafe("```swift\n" + code.joined(separator: "\n") + "\n```"))
        #expect(isSafe("~~~\n" + code.joined(separator: "\n") + "\n~~~\n正文"))
        // 列表项里的围栏同样。
        #expect(isSafe("1. 步骤\n   ```\n" + code.joined(separator: "\n") + "\n   ```\n"))
        // 没写完的围栏（流式回复）直到末尾都是代码。
        #expect(isSafe("```\n" + code.joined(separator: "\n")))
    }

    @Test("围栏要用同样的字符关，且不能比开头短；反引号围栏的信息串里有反引号时它不是围栏")
    func fencesFollowCommonMark() {
        let deep = String(repeating: "> ", count: 30) + "x"
        // 用 ``` 开、用 ~~~ 关不了：后面的深引用仍在代码里。
        #expect(isSafe("```\n~~~\n\(deep)\n```"))
        // 开头四个，三个关不了。
        #expect(isSafe("````\n```\n\(deep)\n````"))
        // 关掉之后就是正文了。
        #expect(!isSafe("```\ncode\n```\n\(deep)"))
        // 信息串里有反引号：这是行内代码，不是围栏，后面的深引用要算。
        #expect(!isSafe("```x`y\n\(deep)"))
    }

    @Test("行内代码里的星号不是强调")
    func ignoresDelimitersInCodeSpans() {
        let code = (0..<40).map { _ in "`*a`" }.joined(separator: " ")
        #expect(isSafe(code))
        #expect(isSafe("``" + String(repeating: "*a ", count: 40) + "``"))
        // 反引号没有配对时它们是普通字符，后面的星号要算。
        #expect(!isSafe("` " + String(repeating: "*a ", count: 40)))
    }

    @Test("开了就关的强调不累积；词中间的下划线与星号不算开头")
    func closedEmphasisDoesNotAccumulate() {
        #expect(isSafe((0..<200).map { _ in "**粗** *斜* ~~删~~ _下_" }.joined(separator: " ")))
        #expect(isSafe((0..<200).map { _ in "snake_case_name" }.joined(separator: " ")))
        #expect(isSafe((0..<200).map { _ in "2*3*4" }.joined(separator: " ")))
        #expect(isSafe((0..<200).map { _ in "![图](u)" }.joined(separator: " ")))
    }

    @Test("空行、列表项、标题、分隔线与表格的单元格各自开始新的段落")
    func paragraphBoundariesResetInline() {
        let open = String(repeating: "*a ", count: 15)
        #expect(isSafe([open, open, open].joined(separator: "\n\n")))
        #expect(isSafe([open, open, open].map { "- " + $0 }.joined(separator: "\n")))
        #expect(isSafe([open, open, open].map { "# " + $0 }.joined(separator: "\n")))
        #expect(isSafe([open, "---", open].joined(separator: "\n")))
        #expect(isSafe("| " + [open, open, open].joined(separator: " | ") + " |"))
        // 反过来，没有这些边界就是同一个段落，要累加。
        #expect(!isSafe([open, open, open].joined(separator: "\n")))
    }

    @Test("很长的一行也很快：没有配对的反引号不会让扫描变成平方")
    func staysLinearOnPathologicalBackticks() {
        // 长度各不相同、互不配对的反引号串：每一串都要往后找配对。
        let line = (1..<1200).map { String(repeating: "`", count: $0) }.joined(separator: " ")
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = isSafe(line) }
        #expect(elapsed < .seconds(2))
    }

    @Test("换行符是 CRLF 也一样")
    func handlesCRLF() {
        #expect(isSafe("```\r\n" + String(repeating: "> ", count: 30) + "x\r\n```\r\n"))
        #expect(!isSafe(String(repeating: "> ", count: 30) + "x\r\n"))
    }
}
