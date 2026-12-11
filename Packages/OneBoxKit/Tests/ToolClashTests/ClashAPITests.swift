import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolClash

struct ClashAPITests {
    private let stateBody: JSONValue = .object([
        "online": .bool(true), "problem": .string(""), "message": .string(""),
        "controller": .string("http://127.0.0.1:9090"), "version": .string("v1.19.33"), "mode": .string("rule"),
        "mixed_port": .number(7890), "http_port": .number(0), "socks_port": .number(0), "traffic": .null,
        "groups": .array([]),
        "subscription": .object([
            "configured": .bool(false), "provider": .bool(false), "nodes": .number(0), "pending": .bool(false),
            "updated_at": .string(""), "interval_hours": .number(0), "error": .string(""), "warning": .string(""),
        ]),
    ])

    /// bodyObject 把请求体当 JSON 对象读出来：键的顺序不是接口契约，比较内容就够了。
    private func bodyObject(_ sent: StubTransport.SentRequest) throws -> [String: String] {
        let data = try #require(sent.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    @Test("读状态走 GET /api/clash/state")
    func readsState() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/clash/state", .ok(stateBody))
        let state = try await LiveClashAPI(client: h.api).state()
        #expect(state.online)
        #expect(state.version == "v1.19.33")
        #expect(state.traffic == nil)
        #expect(h.transport.requests("GET", "/api/clash/state").count == 1)
    }

    @Test("读状态失败时抛服务器的原话，由界面就地展示")
    func stateFailureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/clash/state", .apiFailure(status: 500, message: "服务器内部错误"))
        do {
            _ = try await LiveClashAPI(client: h.api).state()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "服务器内部错误")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("切换模式走 PUT /api/clash/mode，请求体是 {mode}")
    func setsTheMode() async throws {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/clash/mode", .ok(.object(["mode": .string("global")])))
        try await LiveClashAPI(client: h.api).setMode(.global)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(sent.path == "/api/clash/mode")
        #expect(try bodyObject(sent) == ["mode": "global"])
        #expect(sent.header("Content-Type") == "application/json")
    }

    @Test("选节点走 PUT /api/clash/select，请求体是 {group, node}，名字原样带上（含空格、斜杠与国旗）")
    func selectsANode() async throws {
        let h = APIHarness()
        h.transport.stub(
            "PUT", "/api/clash/select",
            .ok(.object(["group": .string("手动/选择 1"), "node": .string("🇯🇵 日本/东京 02")])))
        try await LiveClashAPI(client: h.api).select(group: "手动/选择 1", node: "🇯🇵 日本/东京 02")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "PUT")
        #expect(try bodyObject(sent) == ["group": "手动/选择 1", "node": "🇯🇵 日本/东京 02"])
    }

    @Test("节点被去掉时 404 与服务器的原话")
    func selectRefusal() async {
        let h = APIHarness()
        h.transport.stub("PUT", "/api/clash/select", .apiFailure(status: 404, message: "这个代理组里没有这个节点。"))
        do {
            try await LiveClashAPI(client: h.api).select(group: "自动故障转移", node: "不存在")
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 404)
            #expect(error.message == "这个代理组里没有这个节点。")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }

    @Test("取消固定走 POST /api/clash/unpin，请求体是 {group}")
    func unpins() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/clash/unpin", .ok(.object(["group": .string("自动故障转移")])))
        try await LiveClashAPI(client: h.api).unpin(group: "自动故障转移")
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(try bodyObject(sent) == ["group": "自动故障转移"])
    }

    @Test("测速走 POST /api/clash/test，请求体是 {group}，读出总数与测通数")
    func testsAGroup() async throws {
        let h = APIHarness()
        h.transport.stub("POST", "/api/clash/test", .ok(.object(["total": .number(4), "alive": .number(3)])))
        let result = try await LiveClashAPI(client: h.api).test(group: "自动故障转移")
        #expect(result == ClashTestResult(total: 4, alive: 3))
        #expect(try bodyObject(try #require(h.transport.lastRequest)) == ["group": "自动故障转移"])
    }

    @Test("更新订阅走 POST /api/clash/subscription/refresh，没有请求体，时限放宽到 60 秒")
    func refreshesTheSubscriptionWithALongTimeout() async throws {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/clash/subscription/refresh",
            .ok(.object(["nodes": .number(15), "updated_at": .string("2026-12-08T09:30:00Z")])))
        let result = try await LiveClashAPI(client: h.api).refreshSubscription()
        #expect(result == ClashSubscriptionResult(nodes: 15, updatedAt: "2026-12-08T09:30:00Z"))
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "POST")
        #expect(sent.body == nil)
        #expect(sent.urlRequest.timeoutInterval == 60)
    }

    @Test("别的请求没有被放宽时限")
    func otherRequestsKeepTheDefaultTimeout() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/clash/state", .ok(stateBody))
        _ = try await LiveClashAPI(client: h.api).state()
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.urlRequest.timeoutInterval < 60)
    }

    @Test("订阅拉不到时 502 与服务器的原话")
    func refreshRefusal() async {
        let h = APIHarness()
        h.transport.stub(
            "POST", "/api/clash/subscription/refresh",
            .apiFailure(status: 502, message: "订阅服务器说没有权限（HTTP 403）：多半是链接过期了。"))
        do {
            _ = try await LiveClashAPI(client: h.api).refreshSubscription()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 502)
            #expect(error.message == "订阅服务器说没有权限（HTTP 403）：多半是链接过期了。")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}
