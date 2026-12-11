import Foundation
import Testing

@testable import ToolAgent

struct MarkdownLinksTests {
    private func url(_ text: String) -> URL {
        URL(string: text)!
    }

    // MARK: 哪些地址可点

    @Test("只有带主机名的 https 地址可点，协议名不分大小写")
    func onlyHTTPSWithAHost() {
        #expect(MarkdownLinks.safeURL("https://example.com/a?b=1") == url("https://example.com/a?b=1"))
        #expect(MarkdownLinks.safeURL("HTTPS://EXAMPLE.COM") != nil)
        #expect(MarkdownLinks.safeURL("https://192.168.1.1:8443/x") != nil)
    }

    @Test(
        "别的一律不可点",
        arguments: [
            "http://example.com", "mailto:a@example.com", "javascript:alert(1)", "data:text/html,x",
            "file:///etc/passwd",
            "ftp://example.com", "tel:10086", "//example.com/x", "/relative", "relative/path", "#anchor", "",
            "https://", "https:///x", "https:example.com", " https://example.com", "\thttps://example.com",
        ])
    func everythingElseIsNotALink(address: String) {
        #expect(MarkdownLinks.safeURL(address) == nil)
    }

    // MARK: 裸写的网址

    private func autolink(_ text: String) -> [MarkdownInline] {
        MarkdownLinks.autolink(text)
    }

    @Test("夹在文字中间的网址被切出来，前后的文字原样留着")
    func cutsAnAddressOutOfRunningText() {
        let address = "https://example.com/a?b=1"
        #expect(autolink("看 \(address) 吧") == [.text("看 "), .link([.text(address)], url(address)), .text(" 吧")])
        #expect(autolink(address) == [.link([.text(address)], url(address))])
    }

    @Test("句末的标点不属于网址")
    func trailingPunctuationIsNotPartOfTheAddress() {
        for mark in [".", ",", ":", ";", "!", "?", "'", "\"", "*", "_", "~", "?!.."] {
            let address = "https://example.com/a"
            #expect(
                autolink("见 \(address)\(mark)") == [.text("见 "), .link([.text(address)], url(address)), .text(mark)],
                "\(mark)")
        }
    }

    @Test("成对的括号属于网址，不成对的右括号不属于")
    func parenthesesAreBalanced() {
        let wiki = "https://en.wikipedia.org/wiki/Foo_(bar)"
        #expect(autolink(wiki) == [.link([.text(wiki)], url(wiki))])
        #expect(autolink("(\(wiki))") == [.text("("), .link([.text(wiki)], url(wiki)), .text(")")])
        let plain = "https://example.com/a"
        #expect(autolink("(\(plain)).") == [.text("("), .link([.text(plain)], url(plain)), .text(").")])
    }

    @Test("遇到非 ASCII 字符就结束：中文里网址后面常紧跟全角的逗号与句号")
    func stopsAtNonASCII() {
        let address = "https://example.com/a"
        #expect(autolink("\(address)，然后") == [.link([.text(address)], url(address)), .text("，然后")])
        #expect(autolink("地址：\(address)。") == [.text("地址："), .link([.text(address)], url(address)), .text("。")])
    }

    @Test("一段文字里的好几个网址各自成链接")
    func severalAddresses() {
        let first = "https://a.example/x"
        let second = "https://b.example/y"
        #expect(
            autolink("\(first) 和 \(second)")
                == [.link([.text(first)], url(first)), .text(" 和 "), .link([.text(second)], url(second))])
    }

    @Test("不是 https 的、没有主机名的，都留作文字")
    func leavesTheRestAsText() {
        for text in [
            "http://example.com", "ftp://example.com/x", "www.example.com", "https://", "https://。", "https:// x",
        ] {
            #expect(autolink(text) == [.text(text)], "\(text)")
        }
        #expect(autolink("") == [])
    }

    @Test("成串的右括号不会让扫描变慢")
    func manyClosingParenthesesStayFast() {
        let text = "https://example.com/" + String(repeating: ")", count: 200_000)
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = autolink(text) }
        #expect(elapsed < .seconds(2))
    }
}
