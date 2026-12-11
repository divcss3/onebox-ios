import Foundation
import OneBoxCore
import Testing

@Suite("敲门链接：从一条链接里解出服务器与口令")
struct KnockLinkTests {
    private func parse(_ text: String) throws -> KnockLink { try KnockLink.parse(text) }

    // MARK: 合法的写法

    @Test("合法的 https 链接：服务器地址是协议加主机，口令原样取出")
    func plain() throws {
        let link = try parse(AuthFixture.link())
        #expect(link.server.url.absoluteString == "https://box.example.test")
        #expect(link.server.host == "box.example.test")
        #expect(link.secret.revealed == AuthFixture.secret)
    }

    @Test("带端口、结尾斜杠，协议与主机大小写混写都认；服务器地址统一写成小写")
    func decorated() throws {
        let link = try parse("HTTPS://Box.Example.Test:8443/\(AuthFixture.secret)/")
        #expect(link.server.url.absoluteString == "https://box.example.test:8443")
        #expect(link.secret.revealed == AuthFixture.secret)
    }

    @Test("口令区分大小写：不会被一并转成小写")
    func secretKeepsItsCase() throws {
        let link = try parse("https://BOX.example.test/FixtureSecret_0000000001")
        #expect(link.secret.revealed == "FixtureSecret_0000000001")
    }

    @Test("查询串与片段被忽略，口令里的下划线与短横线都是合法字符")
    func queryAndFragmentAreIgnored() throws {
        let link = try parse("https://box.example.test/Fixture-Secret_000000001?from=chat&x=1#top")
        #expect(link.secret.revealed == "Fixture-Secret_000000001")
        #expect(link.server.url.absoluteString == "https://box.example.test")
    }

    @Test("http 也能解析，能不能连由系统的传输安全策略决定；内网地址带端口照样认")
    func plainHTTP() throws {
        let link = try parse("http://192.0.2.7:18080/\(AuthFixture.secret)")
        #expect(link.server.url.absoluteString == "http://192.0.2.7:18080")
        #expect(link.server.host == "192.0.2.7")
    }

    @Test("IPv6 的内网地址要带方括号，端口照样认")
    func ipv6() throws {
        let link = try parse("http://[fd00::1]:18080/\(AuthFixture.secret)")
        #expect(link.server.url.absoluteString == "http://[fd00::1]:18080")
        #expect(link.server.host == "[fd00::1]")
        #expect(ServerAddress("http://[fd00::1]:18080") == link.server)
    }

    @Test("首尾的空白与换行被去掉：从聊天软件里粘贴常常带着")
    func surroundingWhitespace() throws {
        let link = try parse("  \n\t\(AuthFixture.link())\n ")
        #expect(link.secret.revealed == AuthFixture.secret)
    }

    // MARK: 不合法的写法

    @Test("空串与只有空白：要求先粘贴链接")
    func empty() {
        #expect(throws: KnockLinkError.empty) { try parse("") }
        #expect(throws: KnockLinkError.empty) { try parse("  \n ") }
    }

    @Test("口令长度不是 24 位：太短、太长都不认")
    func wrongLength() {
        #expect(throws: KnockLinkError.badSecret) { try parse(AuthFixture.link(secret: "FixtureSecret_000000001")) }
        #expect(throws: KnockLinkError.badSecret) { try parse(AuthFixture.link(secret: "FixtureSecret_00000000011")) }
    }

    @Test(
        "口令里有不允许的字符：标点、百分号编码、非 ASCII 字母都不认",
        arguments: [
            "FixtureSecret_000000000!", "FixtureSecret_000000%201", "FixtureSecret_00000000é1",
            "FixtureSecret.0000000001",
        ])
    func wrongCharacters(secret: String) {
        #expect(throws: KnockLinkError.badSecret) { try parse(AuthFixture.link(secret: secret)) }
    }

    @Test("没有路径：缺口令")
    func noSecret() {
        #expect(throws: KnockLinkError.noSecret) { try parse("https://box.example.test") }
        #expect(throws: KnockLinkError.noSecret) { try parse("https://box.example.test/") }
    }

    @Test("路径多于一段，或者斜杠重复：不是敲门链接的形状")
    func extraPath() {
        #expect(throws: KnockLinkError.badPath) { try parse("https://box.example.test/a/\(AuthFixture.secret)") }
        #expect(throws: KnockLinkError.badPath) { try parse("https://box.example.test/\(AuthFixture.secret)/a") }
        #expect(throws: KnockLinkError.badPath) { try parse("https://box.example.test//\(AuthFixture.secret)") }
    }

    @Test("没有主机")
    func noHost() {
        #expect(throws: KnockLinkError.noHost) { try parse("https:///\(AuthFixture.secret)") }
    }

    @Test("没有协议或协议不是 http / https")
    func scheme() {
        #expect(throws: KnockLinkError.unsupportedScheme) { try parse("box.example.test/\(AuthFixture.secret)") }
        #expect(throws: KnockLinkError.unsupportedScheme) { try parse(AuthFixture.secret) }
        #expect(throws: KnockLinkError.unsupportedScheme) { try parse("ftp://box.example.test/\(AuthFixture.secret)") }
    }

    @Test("链接里带用户名或密码：拒绝，别让另一个秘密也混进来")
    func credentialsInLink() {
        #expect(throws: KnockLinkError.hasCredentials) {
            try parse("https://user:pw@box.example.test/\(AuthFixture.secret)")
        }
        #expect(throws: KnockLinkError.hasCredentials) {
            try parse("https://user@box.example.test/\(AuthFixture.secret)")
        }
    }

    @Test("中间有空格或根本不是链接")
    func notALink() {
        #expect(throws: KnockLinkError.self) { try parse("https://box.example.test/Fixture Secret_000000001") }
        #expect(throws: KnockLinkError.self) { try parse("你好，这不是链接") }
    }

    @Test("每一种失败都有一句对用户说的话，而且话里没有口令")
    func messages() {
        let cases: [KnockLinkError] = [
            .empty, .notALink, .unsupportedScheme, .noHost, .hasCredentials, .noSecret, .badPath, .badSecret,
        ]
        for failure in cases {
            #expect(!failure.message.isEmpty)
            #expect(!failure.message.contains(AuthFixture.secret))
        }
        #expect(KnockLinkError.empty.message != KnockLinkError.badPath.message)
    }

    // MARK: 口令不会被意外打印出来

    @Test("打印、插值、dump 一条链接或一个口令，都只看到占位，看不到口令原文")
    func secretNeverPrints() throws {
        let link = try parse(AuthFixture.link())
        var dumped = ""
        dump(link, to: &dumped)
        var dumpedSecret = ""
        dump(link.secret, to: &dumpedSecret)
        let renderings = [
            String(describing: link), "\(link)", String(reflecting: link), dumped,
            String(describing: link.secret), "\(link.secret)", String(reflecting: link.secret), dumpedSecret,
            "\(Optional(link.secret) as GateSecret?)",
        ]
        for text in renderings {
            #expect(!text.contains(AuthFixture.secret), "口令不该出现在：\(text)")
        }
        #expect(String(describing: link).contains(AuthFixture.host))
    }

    @Test("口令是值：相同的相等，不同的不等")
    func equality() throws {
        #expect(GateSecret(AuthFixture.secret) == GateSecret(AuthFixture.secret))
        #expect(GateSecret(AuthFixture.secret) != GateSecret(AuthFixture.otherSecret))
        #expect(GateSecret("太短") == nil)
    }
}

@Suite("服务器地址：只有协议、主机与端口")
struct ServerAddressTests {
    @Test("写全的地址原样认下，不带结尾斜杠")
    func full() throws {
        let address = try #require(ServerAddress("https://box.example.test"))
        #expect(address.url.absoluteString == "https://box.example.test")
        #expect(address.description == "https://box.example.test")
    }

    @Test("没写协议当作 https；首尾空白去掉；主机统一小写")
    func normalised() throws {
        #expect(ServerAddress("box.example.test")?.url.absoluteString == "https://box.example.test")
        #expect(ServerAddress("  Box.Example.TEST:8443  ")?.url.absoluteString == "https://box.example.test:8443")
        #expect(ServerAddress("HTTP://192.0.2.7:18080/")?.url.absoluteString == "http://192.0.2.7:18080")
    }

    @Test("同一个服务器的不同写法相等，可以拿来比较「是不是同一个服务器」")
    func equalAcrossSpellings() {
        #expect(ServerAddress("https://BOX.example.test") == ServerAddress("box.example.test"))
        #expect(ServerAddress("https://box.example.test") != ServerAddress("https://box.example.test:8443"))
    }

    @Test(
        "不合格的地址：空串、别的协议、带路径、带用户名、带查询串、端口越界、缺主机",
        arguments: [
            "", "   ", "ftp://box.example.test", "https://box.example.test/tools/files",
            "https://box.example.test/FixtureSecret_0000000001", "https://user:pw@box.example.test",
            "https://box.example.test?x=1", "https://box.example.test:99999", "https://", "https://:8443",
            "你好", "box example test",
        ])
    func rejected(text: String) {
        #expect(ServerAddress(text) == nil)
    }
}
