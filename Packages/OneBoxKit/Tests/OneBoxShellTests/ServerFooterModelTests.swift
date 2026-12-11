import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import OneBoxShell

@MainActor
@Suite("ServerFooterModel：面板页脚里的服务器版本与 IPv6")
struct ServerFooterModelTests {
    @Test("版本来自 /healthz（在 /api 之外，带着门禁令牌），IPv6 来自 /api/auth/me")
    func loadsBothReadings() async throws {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .ok(["status": "ok", "version": "V26.12.9"]))
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true, "email": "me@example.test", "ipv6": true]))
        let model = ServerFooterModel(api: h.api)

        await model.load()

        #expect(model.serverVersion == "V26.12.9")
        #expect(model.viaIPv6)
        let health = try #require(h.transport.requests("GET", "/healthz").first)
        #expect(health.header("X-Gate-Token") == fakeGateToken)
        #expect(h.transport.requests("GET", "/api/auth/me").count == 1)
    }

    @Test("服务器没说 ipv6 就当不是")
    func missingIPv6IsFalse() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .ok(["version": "V26.12.9"]))
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true, "email": "me@example.test"]))
        let model = ServerFooterModel(api: h.api)

        await model.load()

        #expect(!model.viaIPv6)
    }

    @Test("两项各自失败也不弹提示：取不到的那项留空，另一项照常")
    func failuresAreSilentAndIndependent() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .apiFailure(status: 503, message: "数据库不可用"))
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true, "ipv6": true]))
        let model = ServerFooterModel(api: h.api)

        await model.load()

        #expect(model.serverVersion == nil)
        #expect(model.viaIPv6)

        let other = ShellHarness()
        other.transport.stub("GET", "/healthz", .ok(["version": "V26.12.9"]))
        other.transport.stub("GET", "/api/auth/me", .apiFailure(status: 500, message: "服务器出错"))
        let second = ServerFooterModel(api: other.api)

        await second.load()

        #expect(second.serverVersion == "V26.12.9")
        #expect(!second.viaIPv6)
    }

    @Test("401 不触发全局的未授权处理：页脚只是点缀，不该替认证流程做主")
    func unauthorizedStaysQuiet() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .apiFailure(status: 401, message: "请先登录"))
        h.transport.stub("GET", "/api/auth/me", .apiFailure(status: 401, message: "请先登录"))
        let model = ServerFooterModel(api: h.api)

        await model.load()

        #expect(h.unauthorized.count == 0)
    }

    @Test("再次加载会重新问：服务器升级后下次打开面板就是新版本；失败不会抹掉已有的读数")
    func reloadingRefreshesAndKeepsWhatItHasOnFailure() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true, "ipv6": false]))
        h.transport.stub("GET", "/healthz", .ok(["version": "V26.12.9"]))
        h.transport.stub("GET", "/healthz", .ok(["version": "V26.12.10"]))
        h.transport.stub("GET", "/healthz", .apiFailure(status: 503, message: "数据库不可用"))
        let model = ServerFooterModel(api: h.api)

        await model.load()
        #expect(model.serverVersion == "V26.12.9")
        await model.load()
        #expect(model.serverVersion == "V26.12.10")
        await model.load()
        #expect(model.serverVersion == "V26.12.10")
    }

    @Test("IPv6 这一项后来取不到时保留原来的值，不当成「不是」")
    func ipv6KeepsItsValueWhenALaterLoadFails() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .ok(["version": "V26.12.9"]))
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true, "ipv6": true]))
        h.transport.stub("GET", "/api/auth/me", .apiFailure(status: 500, message: "服务器出错"))
        let model = ServerFooterModel(api: h.api)

        await model.load()
        #expect(model.viaIPv6)
        await model.load()
        #expect(model.viaIPv6)
    }

    @Test("页脚文字：App 版本在前，服务器版本在后；没取到服务器版本就只写 App 版本")
    func summaryText() async {
        let h = ShellHarness()
        h.transport.stub("GET", "/healthz", .ok(["version": "V26.12.9"]))
        h.transport.stub("GET", "/api/auth/me", .ok(["authenticated": true]))
        let model = ServerFooterModel(api: h.api)

        #expect(model.summary(appVersion: "1.2.3") == "App 1.2.3")
        await model.load()
        #expect(model.summary(appVersion: "1.2.3") == "App 1.2.3 · 服务器 V26.12.9")
    }
}
