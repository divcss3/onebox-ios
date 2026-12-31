import Foundation
import OneBoxCore
import OneBoxDesign
import SwiftUI
import Testing

@testable import ToolV2ex

struct V2exFormatTests {
    private let base: Int64 = 1_798_338_600

    private func relative(_ secondsAgo: Int64) -> String {
        let now = Date(timeIntervalSince1970: TimeInterval(base))
        return V2exFormat.relativeTime(base - secondsAgo, now: now, timeZone: TimeZone(secondsFromGMT: 8 * 3600)!)
    }

    @Test("没有时间戳或时间戳为 0 写空串")
    func invalidTimes() {
        #expect(relative(0) == "刚刚")
        #expect(V2exFormat.relativeTime(0) == "")
        #expect(V2exFormat.relativeTime(-1) == "")
        #expect(V2exFormat.absoluteTime(0) == "")
    }

    @Test("相对时间与 Web 一样：不到一分钟写刚刚，一小时内写分钟，1–24 小时保留分钟")
    func relativeMinutesAndHours() {
        #expect(relative(0) == "刚刚")
        #expect(relative(59) == "刚刚")
        #expect(relative(60) == "1 分钟前")
        #expect(relative(59 * 60) == "59 分钟前")
        #expect(relative(60 * 60) == "1 小时前")
        #expect(relative(60 * 60 + 61) == "1 小时 1 分钟前")
        #expect(relative(75 * 60) == "1 小时 15 分钟前")
        #expect(relative(23 * 3600 + 59 * 60) == "23 小时 59 分钟前")
    }

    @Test("超过一天写天数，满七天写本地日期；未来的时间戳当刚刚")
    func relativeDays() {
        #expect(relative(24 * 3600) == "1 天前")
        #expect(relative(6 * 86400) == "6 天前")
        #expect(relative(7 * 86400) == "2026-12-20")
        #expect(relative(-120) == "刚刚")
    }

    @Test("精确时间按给定时区的 yyyy-MM-dd HH:mm 写法")
    func absoluteTime() {
        let shanghai = TimeZone(secondsFromGMT: 8 * 3600)!
        #expect(V2exFormat.absoluteTime(base, timeZone: shanghai) == "2026-12-27 10:30")
        #expect(V2exFormat.absoluteTime(base, timeZone: TimeZone(secondsFromGMT: 0)!) == "2026-12-27 02:30")
    }
}

struct V2exMessagesTests {
    @Test("主题卡片的读屏摘要不含最后回复人，保留相对与完整时间")
    func topicSummaryOmitsLastReplyBy() {
        let item = sampleTopicSummary()
        let now = Date(timeIntervalSince1970: TimeInterval(item.lastTouched))
        let summary = V2exMessages.topicSummary(item, now: now)
        for piece in [item.title, item.nodeTitle, item.author, "12 赞同", "12 条回复", "刚刚"] {
            #expect(summary.contains(piece), "摘要缺少「\(piece)」：\(summary)")
        }
        #expect(!summary.contains("最后回复"))
        #expect(!summary.contains(item.lastReplyBy))
    }
}

struct V2exImageTests {
    @Test("代理只认 HTTPS 的 v2ex.com / v2ex.co 及其子域名，协议相对地址补成 https")
    func proxiableURLs() {
        let accepted = [
            "https://cdn.v2ex.com/avatar/alice.png",
            "https://v2ex.com/x.png",
            "https://img.v2ex.co/x.png",
            "https://v2ex.co/x.png",
            "//cdn.v2ex.com/avatar/a.png",
            "https://cdn.v2ex.com:443/a.png",
        ]
        for raw in accepted {
            #expect(V2exImageURL.proxiableURL(raw) != nil, "应当允许：\(raw)")
            #expect(V2exImageURL.query(for: raw)?.name == "url")
        }
        let rejected = [
            "",
            "   ",
            "http://cdn.v2ex.com/a.png",
            "https://evilv2ex.com/a.png",
            "https://v2ex.com.evil.test/a.png",
            "https://user:pass@cdn.v2ex.com/a.png",
            "https://cdn.v2ex.com:8443/a.png",
            "ftp://cdn.v2ex.com/a.png",
            "/avatar/a.png",
            "data:image/png;base64,AAAA",
        ]
        for raw in rejected {
            #expect(V2exImageURL.proxiableURL(raw) == nil, "应当拒绝：\(raw)")
            #expect(V2exImageURL.query(for: raw) == nil)
        }
    }

    @Test("前缀 // 的地址查询项里是补全后的 https 地址")
    func protocolRelativeQuery() {
        let item = V2exImageURL.query(for: "//cdn.v2ex.com/avatar/a.png")
        #expect(item == URLQueryItem(name: "url", value: "https://cdn.v2ex.com/avatar/a.png"))
    }

    @Test("外链直连只认 https 且排除 V2EX 自家域名，与代理判断分开")
    func directURLRules() {
        #expect(V2exImageURL.directURL("https://example.test/a.png")?.absoluteString == "https://example.test/a.png")
        #expect(V2exImageURL.directURL("//example.test/a.png")?.absoluteString == "https://example.test/a.png")
        #expect(V2exImageURL.directURL("https://cdn.v2ex.com/a.png") == nil)
        #expect(V2exImageURL.directURL("https://v2ex.co/a.png") == nil)
        for raw in [
            "",
            "http://example.test/a.png",
            "https://user:pass@example.test/a.png",
            "https://example.test:8443/a.png",
            "ftp://example.test/a.png",
            "data:image/png;base64,AAAA",
        ] {
            #expect(V2exImageURL.directURL(raw) == nil, "外链直连应当拒绝：\(raw)")
        }
        #expect(V2exImageURL.proxiableURL("https://cdn.v2ex.com/a.png") != nil)
        #expect(V2exImageURL.proxiableURL("https://example.test/a.png") == nil)
    }

    @Test("Markdown 链接只放行 http、https 与 mailto，别的协议与相对地址都丢掉")
    func safeLinks() {
        #expect(V2exImageURL.safeLink("https://v2ex.com/t/1001")?.absoluteString == "https://v2ex.com/t/1001")
        #expect(V2exImageURL.safeLink("http://example.test/a")?.absoluteString == "http://example.test/a")
        #expect(V2exImageURL.safeLink("mailto:me@example.test")?.absoluteString == "mailto:me@example.test")
        for raw in ["javascript:alert(1)", "data:text/html,hi", "/go/share", "v2ex.com", "", "http://"] {
            #expect(V2exImageURL.safeLink(raw) == nil, "应当拒绝：\(raw)")
        }
    }
}

struct V2exThreadsTests {
    @Test("回复按楼层升序组成树再深度优先摊平，父节点在前")
    func buildsTree() {
        let replies = [
            sampleReply(id: 4, floor: 4, parentID: 0, content: "顶层二"),
            sampleReply(id: 2, floor: 2, parentID: 1, content: "子"),
            sampleReply(id: 1, floor: 1, parentID: 0, content: "顶层一"),
            sampleReply(id: 3, floor: 3, parentID: 2, content: "孙"),
        ]
        let rows = V2exThreads.rows(replies)
        #expect(rows.map(\.reply.id) == [1, 2, 3, 4])
        #expect(rows.map(\.depth) == [0, 1, 2, 0])
    }

    @Test("指向自己、未来楼层或不存在的父节点都退回顶层；楼层相同按编号排")
    func dirtyParentsFallBackToRoot() {
        let replies = [
            sampleReply(id: 1, floor: 1, parentID: 1),
            sampleReply(id: 2, floor: 1, parentID: 9),
            sampleReply(id: 3, floor: 1, parentID: 2),
            sampleReply(id: 4, floor: 1, parentID: 3),
        ]
        let rows = V2exThreads.rows(replies)
        #expect(rows.map(\.reply.id) == [1, 2, 3, 4])
        #expect(rows.map(\.depth) == [0, 0, 1, 2])
    }

    @Test("很长的回复链也能线性摊平，不靠递归")
    func longChain() {
        let replies = (1...500).map { index in
            sampleReply(id: index, floor: index, parentID: index == 1 ? 0 : index - 1)
        }
        let rows = V2exThreads.rows(replies)
        #expect(rows.count == 500)
        #expect(rows.first?.depth == 0)
        #expect(rows.last?.depth == 499)
        #expect(rows.last?.reply.id == 500)
    }

    @Test("空回复得到空数组")
    func emptyReplies() {
        #expect(V2exThreads.rows([]).isEmpty)
    }
}

struct V2exMarkdownTests {
    private func text(_ inlines: [V2exMarkdownInline]) -> String {
        inlines.map { inline in
            switch inline {
            case .text(let value), .code(let value): value
            case .strong(let inner), .emphasis(let inner), .strikethrough(let inner): text(inner)
            case .link(let inner, _): text(inner)
            case .image(_, let alt): alt
            case .lineBreak: "\n"
            }
        }.joined()
    }

    @Test("段落、标题、分隔线、引用、代码块与列表")
    func blocks() {
        let blocks = V2exMarkdownParser.parse(
            """
            # 标题

            第一段
            换行继续

            ### 小标题

            ---

            > 引用一
            > 引用二

            ```swift
            let x = 1
            ```

            - 甲
            - 乙

            1. 一
            2. 二
            """)
        #expect(blocks.count == 8)
        guard case .heading(let level, let title) = blocks[0] else {
            Issue.record("第一个块应当是标题")
            return
        }
        #expect(level == 1)
        #expect(text(title) == "标题")
        guard case .paragraph(let paragraph) = blocks[1] else {
            Issue.record("应当有段落")
            return
        }
        #expect(text(paragraph) == "第一段\n换行继续")
        guard case .heading(let subLevel, let subTitle) = blocks[2] else {
            Issue.record("应当有二级标题")
            return
        }
        #expect(subLevel == 3)
        #expect(text(subTitle) == "小标题")
        #expect(blocks[3] == .rule)
        guard case .quote(let quoted) = blocks[4], case .paragraph(let quotedText) = quoted.first else {
            Issue.record("应当有引用")
            return
        }
        #expect(text(quotedText) == "引用一\n引用二")
        #expect(blocks[5] == .code("let x = 1"))
        guard case .list(false, 1, let unordered) = blocks[6] else {
            Issue.record("应当有无序列表")
            return
        }
        #expect(unordered.count == 2)
        guard case .list(true, 1, let ordered) = blocks[7] else {
            Issue.record("应当有有序列表")
            return
        }
        #expect(ordered.count == 2)
    }

    @Test("行内的粗体、斜体、删除线、行内代码、转义与字符引用")
    func inlines() {
        let inlines = V2exMarkdownParser.parseInline(
            "**粗** *斜* ~~删~~ `码` \\*不是斜体\\* a &amp; b &#x4e2d; &bogus;")
        #expect(
            inlines == [
                .strong([.text("粗")]),
                .text(" "),
                .emphasis([.text("斜")]),
                .text(" "),
                .strikethrough([.text("删")]),
                .text(" "),
                .code("码"),
                .text(" *不是斜体* a & b 中 &bogus;"),
            ])
    }

    @Test("链接只保留安全协议，不安全或相对的链接只留文字")
    func links() {
        let safe = V2exMarkdownParser.parseInline("[链接](https://example.test/a?b=1 \"标题\")")
        #expect(safe == [.link([.text("链接")], href: "https://example.test/a?b=1")])
        let unsafe = V2exMarkdownParser.parseInline("[点我](javascript:alert(1))")
        #expect(unsafe == [.text("点我")])
        let relative = V2exMarkdownParser.parseInline("[节点](/go/share)")
        #expect(relative == [.text("节点")])
        let angle = V2exMarkdownParser.parseInline("<https://v2ex.com/t/1> 与 <me@example.test>")
        #expect(
            angle == [
                .link([.text("https://v2ex.com/t/1")], href: "https://v2ex.com/t/1"),
                .text(" 与 "),
                .link([.text("me@example.test")], href: "mailto:me@example.test"),
            ])
        let bare = V2exMarkdownParser.parseInline("看 https://v2ex.com/t/1。")
        #expect(
            bare == [
                .text("看 "),
                .link([.text("https://v2ex.com/t/1")], href: "https://v2ex.com/t/1"),
                .text("。"),
            ])
    }

    @Test("图片保留原始地址；V2EX 图床走代理，https 外链走直连，http 外链与标题里的图片仍只留链接")
    func images() {
        let proxied = V2exMarkdownParser.parseInline("![示例](https://cdn.v2ex.com/img/a.png)")
        #expect(proxied == [.image(url: "https://cdn.v2ex.com/img/a.png", alt: "示例")])
        let segments = V2exMarkdownText.segments(
            proxied, font: Typography.rowTitle, color: Token.ink, flattenImages: false)
        guard case .proxiedImage(let proxiedURL, let proxiedAlt)? = segments.first else {
            Issue.record("V2EX 图床地址应当生成代理图片段")
            return
        }
        #expect(proxiedURL.absoluteString == "https://cdn.v2ex.com/img/a.png")
        #expect(proxiedAlt == "示例")

        let external = V2exMarkdownParser.parseInline("![站外](https://example.test/a.png)")
        let directSegments = V2exMarkdownText.segments(
            external, font: Typography.rowTitle, color: Token.ink, flattenImages: false)
        #expect(directSegments.count == 1)
        guard case .directImage(let directURL, let directAlt)? = directSegments.first else {
            Issue.record("https 外链图片应当生成直连图片段")
            return
        }
        #expect(directURL.absoluteString == "https://example.test/a.png")
        #expect(directAlt == "站外")

        let externalNoAlt = V2exMarkdownText.segments(
            V2exMarkdownParser.parseInline("![](https://example.test/a.png)"), font: Typography.rowTitle,
            color: Token.ink,
            flattenImages: false)
        guard case .directImage(_, let fallbackAlt)? = externalNoAlt.first else {
            Issue.record("空 alt 的外链图片也要生成直连图片段")
            return
        }
        #expect(fallbackAlt == "图片")

        let flattened = V2exMarkdownText.segments(
            external, font: Typography.rowTitle, color: Token.ink, flattenImages: true)
        guard case .text(let flattenedText)? = flattened.first else {
            Issue.record("标题与表格里的图片仍压成链接文字")
            return
        }
        #expect(flattenedText.runs.first?.link?.absoluteString == "https://example.test/a.png")

        let insecure = V2exMarkdownParser.parseInline("![明文](http://example.test/a.png)")
        let insecureSegments = V2exMarkdownText.segments(
            insecure, font: Typography.rowTitle, color: Token.ink, flattenImages: false)
        guard case .text(let linked)? = insecureSegments.first else {
            Issue.record("http 外链不直连，仍应当是文字链接")
            return
        }
        #expect(String(linked.characters) == "明文")
        #expect(linked.runs.first?.link?.absoluteString == "http://example.test/a.png")

        let unsafe = V2exMarkdownParser.parseInline("![](javascript:alert(1))")
        let unsafeText = V2exMarkdownText.attributed(
            unsafe, font: Typography.rowTitle, color: Token.ink)
        #expect(String(unsafeText.characters) == "图片")
    }

    @Test("原始 HTML 只当文字显示，不会变成链接或可执行内容")
    func rawHTMLIsText() {
        let blocks = V2exMarkdownParser.parse("<div>你好</div>\n\n<script>alert(1)</script>")
        #expect(blocks.count == 2)
        for block in blocks {
            guard case .paragraph(let inlines) = block else {
                Issue.record("HTML 应当按段落文字处理")
                return
            }
            #expect(
                inlines.allSatisfy {
                    if case .text = $0 { return true }
                    return false
                })
        }
        guard case .paragraph(let first) = blocks[0] else { return }
        #expect(text(first) == "<div>你好</div>")
    }

    @Test("表格、对齐与单元格里的行内格式")
    func table() {
        let blocks = V2exMarkdownParser.parse(
            """
            | 列 | 值 |
            | :--- | ---: |
            | **语言** | Swift |
            | 依赖 | 无 |
            """)
        guard case .table(let table)? = blocks.first else {
            Issue.record("应当解析成表格")
            return
        }
        #expect(table.header.count == 2)
        #expect(table.rows.count == 2)
        #expect(table.alignments == [.leading, .trailing])
        #expect(text(table.header[0]) == "列")
        #expect(text(table.rows[0][0]) == "语言")
        #expect(table.rows[0][0] == [.strong([.text("语言")])])
    }

    @Test("嵌套很深的引用与强调不会把栈用光")
    func deepNestingDoesNotCrash() {
        let quote = V2exMarkdownParser.parse(String(repeating: "> ", count: 200) + "很深")
        #expect(!quote.isEmpty)
        let emphasis = V2exMarkdownParser.parseInline(String(repeating: "**", count: 200) + "x")
        #expect(!emphasis.isEmpty)
    }
}
