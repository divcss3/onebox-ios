import Foundation
import Testing

@testable import ToolAgent

/// 用例对照 Web 的 `AppleMarkdown.test.ts`：同一段原文，两端渲染出的东西要一样；
/// 这里断言的是解析出的树（界面只会画树里有的东西），所以"没有图片、没有 HTML"就是树里没有对应的元素。
struct MarkdownParserTests {
    private func parse(_ source: String) -> [MarkdownBlock] {
        MarkdownParser.parse(source)
    }

    private func paragraph(_ text: String) -> MarkdownBlock {
        .paragraph([.text(text)])
    }

    private func url(_ text: String) -> URL {
        URL(string: text)!
    }

    private func plainText(_ block: MarkdownBlock) -> String {
        guard case .paragraph(let inlines) = block else { return "" }
        return inlines.plainText
    }

    // MARK: 普通的 Markdown

    @Test("标题、强调、行内代码与两种列表")
    func rendersHeadingsEmphasisListsAndInlineCode() {
        let blocks = parse("# 标题\n\n一段 **加粗** 和 *斜体* 以及 `code`。\n\n- 甲\n- 乙\n\n1. 一\n2. 二")
        #expect(
            blocks == [
                .heading(level: 1, [.text("标题")]),
                .paragraph([
                    .text("一段 "), .strong([.text("加粗")]), .text(" 和 "), .emphasis([.text("斜体")]),
                    .text(" 以及 "), .code("code"), .text("。"),
                ]),
                .list(start: nil, items: [[paragraph("甲")], [paragraph("乙")]]),
                .list(start: 1, items: [[paragraph("一")], [paragraph("二")]]),
            ])
    }

    @Test("围栏代码块原样保留文字，不当 HTML 也不解码实体")
    func keepsFencedCodeExactly() {
        #expect(
            parse("```sh\nsystemctl status onebox <not-a-tag> &amp;\n```")
                == [.code("systemctl status onebox <not-a-tag> &amp;")])
    }

    @Test("行内代码里的实体照打的字符保留")
    func keepsEntitiesInInlineCode() {
        #expect(parse("`&lt;div&gt;`") == [.paragraph([.code("&lt;div&gt;")])])
    }

    @Test("GFM 表格带对齐，删除线也认")
    func rendersTableAlignmentAndStrikethrough() {
        let blocks = parse("| 名称 | 状态 |\n| :-- | --: |\n| a | ok |\n\n~~旧~~")
        #expect(
            blocks == [
                .table(
                    MarkdownTable(
                        alignments: [.leading, .trailing],
                        header: [[.text("名称")], [.text("状态")]],
                        rows: [[[.text("a")], [.text("ok")]]])),
                .paragraph([.strikethrough([.text("旧")])]),
            ])
    }

    @Test("表格没写对齐的列靠前；居中认；短的行补空格，网格才对得齐")
    func tableDefaultsAndPadsRows() {
        let blocks = parse("| a | b | c |\n| - | :-: | - |\n| 1 |\n| 1 | 2 | 3 |")
        guard case .table(let table)? = blocks.first else {
            Issue.record("没有解析出表格")
            return
        }
        #expect(table.alignments == [.leading, .center, .leading])
        #expect(table.rows.map(\.count) == [3, 3])
        #expect(table.rows[0][1].isEmpty)
    }

    @Test("任务列表的勾选框换成符号，不是能点的控件")
    func showsTaskItemsAsPlainMarks() {
        #expect(
            parse("- [x] 做完了\n- [ ] 还没做")
                == [.list(start: nil, items: [[paragraph("☑ 做完了")], [paragraph("☐ 还没做")]])])
    }

    @Test("有序列表的起始号码有意义，要留着")
    func keepsTheStartNumberOfAnOrderedList() {
        #expect(parse("3. 三\n4. 四") == [.list(start: 3, items: [[paragraph("三")], [paragraph("四")]])])
        #expect(parse("1. 一\n2. 二") == [.list(start: 1, items: [[paragraph("一")], [paragraph("二")]])])
    }

    @Test("嵌套的列表在父条目里")
    func nestsAListInsideItsParent() {
        #expect(
            parse("- 父\n  - 子")
                == [.list(start: nil, items: [[paragraph("父"), .list(start: nil, items: [[paragraph("子")]])]])])
    }

    @Test("松散与紧凑的列表都是段落：间距由界面统一定，不看它")
    func looseAndTightItemsAreBothParagraphs() {
        #expect(parse("- 甲\n\n- 乙") == parse("- 甲\n- 乙"))
    }

    @Test("引用、分隔线与硬换行")
    func rendersQuoteRuleAndHardBreak() {
        #expect(
            parse("> 引用\n\n---\n\n行一  \n行二")
                == [.quote([paragraph("引用")]), .rule, .paragraph([.text("行一"), .lineBreak, .text("行二")])])
    }

    @Test("标题的级别夹在 1 到 6 之间；七个井号不是标题")
    func clampsTheHeadingLevel() {
        #expect(parse("###### 六") == [.heading(level: 6, [.text("六")])])
        #expect(parse("####### 七") == [paragraph("####### 七")])
    }

    @Test("裸写的网址变成链接，地址与文字都是它自己")
    func turnsABareAddressIntoALink() {
        let address = "https://example.com/a?b=1"
        #expect(
            parse("看 \(address) 吧") == [.paragraph([.text("看 "), .link([.text(address)], url(address)), .text(" 吧")])])
    }

    @Test("引用式链接跟到它的定义，定义本身不显示")
    func followsAReferenceStyleLink() {
        #expect(
            parse("[用 ref][ref]\n\n[ref]: https://example.com/x")
                == [.paragraph([.link([.text("用 ref")], url("https://example.com/x"))])])
    }

    @Test("链接里的文字可以带样式，里面的网址不再套一层链接")
    func linkTextKeepsItsStyleAndIsNotLinkedAgain() {
        #expect(
            parse("[**粗** 链接](https://example.com)")
                == [.paragraph([.link([.strong([.text("粗")]), .text(" 链接")], url("https://example.com"))])])
        #expect(
            parse("[https://a.example/x](https://b.example/y)")
                == [.paragraph([.link([.text("https://a.example/x")], url("https://b.example/y"))])])
    }

    @Test("空消息什么也不画")
    func emptyMessageIsEmpty() {
        #expect(parse("").isEmpty)
        #expect(parse("  \n\n").isEmpty)
    }

    @Test("流式回复写到一半的 Markdown 不出错，已经写出的部分照常显示")
    func copesWithMarkdownCutOffInTheMiddle() {
        #expect(parse("```js\nconst a = 1\n") == [.code("const a = 1")])
        #expect(parse("**未闭合") == [paragraph("**未闭合")])
        // 网址写到一半时已经像个网址：它成为链接，写完之后换成完整的。文字一个都不能少。
        #expect(parse("[未闭合的链接](https://exa").map(plainText) == ["[未闭合的链接](https://exa"])
        _ = parse("| a | b |\n| - ")
    }

    @Test("一边写一边解析：每一个前缀都不出错")
    func everyPrefixOfARichReplyParses() {
        let reply =
            "# 标题\n\n- **粗** 与 `code`\n- [链接](https://example.com)\n\n> 引用\n\n```sh\nls -la\n```\n\n| a | b |\n| - | - |\n| 1 | 2 |\n"
        for length in 0...reply.count {
            _ = parse(String(reply.prefix(length)))
        }
    }

    // MARK: 文字

    @Test("实体还原成它代表的字符，只还原一遍")
    func decodesEntitiesOnce() {
        #expect(parse("&amp; &lt;div&gt; &copy; &#169; &#x1F600; &quot;") == [paragraph("& <div> © © 😀 \"")])
        #expect(parse("&amp;lt;") == [paragraph("&lt;")])
    }

    @Test("不是实体的东西原样留着")
    func leavesWhatIsNotAnEntity() {
        let text = "AT&T 与 &bogus; 与 &toString; 与 &valueOf;"
        #expect(parse(text) == [paragraph(text)])
    }

    @Test("数字太大的字符引用，cmark 显示替换字符，Web 原样留着；两端在这个角落里不一样（已登记）")
    func anOutOfRangeNumberBecomesTheReplacementCharacter() {
        #expect(parse("&#99999999;") == [paragraph("\u{FFFD}")])
    }

    @Test("不是字符的数字按 CommonMark 显示替换字符")
    func showsTheReplacementCharacterForAnImpossibleNumber() {
        #expect(parse("&#0; &#xD800;") == [paragraph("\u{FFFD} \u{FFFD}")])
    }

    @Test("反斜杠转义的字符显示它自己")
    func showsABackslashEscapedCharacterAsItself() {
        #expect(parse("\\*不是强调\\*") == [paragraph("*不是强调*")])
    }

    @Test("不做智能标点：命令行参数与路径里的 -- 和引号不能被换成别的字符")
    func doesNotSmarten() {
        #expect(parse("\"a\" -- b --- c ... d 'e'") == [paragraph("\"a\" -- b --- c ... d 'e'")])
    }

    @Test("段落里的单个换行是一个空格；两边都是汉字时什么也不加")
    func softBreaks() {
        #expect(parse("line one\nline two") == [paragraph("line one line two")])
        #expect(parse("第一行\n第二行") == [paragraph("第一行第二行")])
        #expect(parse("中文\nabc") == [paragraph("中文 abc")])
        #expect(parse("abc\n中文") == [paragraph("abc 中文")])
    }

    @Test("很长的代码行原样保留，不截断也不折行")
    func keepsAVeryLongCodeLine() {
        let line = String(repeating: "x", count: 200_000)
        #expect(parse("```\n\(line)\n```") == [.code(line)])
    }
}
