import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

private let fakeGateToken = "4102444800." + String(repeating: "0", count: 64)
private let renewedGateToken = "4102444801." + String(repeating: "1", count: 64)
private let fakeSessionToken = "FixtureSession_0000000001"
private let fakeSecret = "FixtureSecret_0000000001"

@Suite("APIClient：未授权与门禁令牌续期")
struct APIClientAuthTests {
    @Test("401 加「请先登录」交给未授权处理器，只一次；调用方照样拿到错误")
    func sendsAGateRefusalToTheUnauthorizedHandler() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .apiFailure(status: 401, message: "请先登录"))

        let error = await failureOf { try await h.api.get("/items") as Empty }

        #expect(error.status == 401)
        #expect(h.unauthorized.count == 1)
    }

    @Test("调用方声明跳过时，401 不触发处理器，只当普通错误抛出")
    func treatsA401AsAnOrdinaryErrorWhenTheCallOptsOut() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/auth/me", .apiFailure(status: 401, message: "请先登录"))

        let error = await failureOf {
            _ = try await h.api.get("/auth/me", options: RequestOptions(skipUnauthorizedHandler: true)) as Empty
        }

        #expect(error.status == 401)
        #expect(error.message == "请先登录")
        #expect(h.unauthorized.count == 0)
    }

    @Test("登录接口自己的 401（验证码不正确或已过期）不是「没登录」，不触发处理器")
    func theLoginEndpointsOwn401DoesNotTriggerTheHandler() async {
        let h = APIHarness()
        h.transport.stub("POST", "/api/auth/login", .apiFailure(status: 401, message: Messages.wrongCode))

        let error = await failureOf { try await h.api.post("/auth/login", body: .json(["code": "000000"])) as Empty }

        #expect(error.message == "验证码不正确或已过期")
        #expect(h.unauthorized.count == 0)
    }

    @Test("只有 401 才算：别的状态码说同样的话不触发")
    func onlyA401CountsAsAGateRefusal() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .apiFailure(status: 403, message: "请先登录"))

        _ = await failureOf { try await h.api.get("/items") as Empty }

        #expect(h.unauthorized.count == 0)
    }

    @Test("没配置未授权处理器时，401 也只是抛出错误")
    func a401WithoutAHandlerJustThrows() async {
        let transport = StubTransport()
        transport.stub("GET", "/api/items", .apiFailure(status: 401, message: "请先登录"))
        let api = APIClient(
            baseURL: URL(string: "https://box.example.test")!, transport: transport, credentials: StubCredentials(),
            log: NoRequestLog())

        let error = await failureOf { try await api.get("/items") as Empty }

        #expect(error.status == 401)
    }

    @Test("响应头 X-Gate-Token-Renewed 带来新门禁令牌：存下来，下一个请求就用它")
    func storesARenewedGateTokenAndUsesItNext() async throws {
        let h = APIHarness(gateToken: fakeGateToken)
        h.transport.stub("GET", "/api/items", .ok(headers: ["X-Gate-Token-Renewed": renewedGateToken]))
        h.transport.stub("GET", "/api/more", .ok())

        _ = try await h.api.get("/items") as Empty
        _ = try await h.api.get("/more") as Empty

        #expect(h.credentials.renewedGateTokens == [renewedGateToken])
        #expect(h.transport.requests("GET", "/api/items").first?.header("X-Gate-Token") == fakeGateToken)
        #expect(h.transport.requests("GET", "/api/more").first?.header("X-Gate-Token") == renewedGateToken)
    }

    @Test("失败的响应上带来的续期令牌同样要存")
    func storesARenewedTokenEvenOnAFailedResponse() async {
        let h = APIHarness(gateToken: fakeGateToken)
        h.transport.stub(
            "GET", "/api/items",
            .apiFailure(status: 500, message: "boom", headers: ["X-Gate-Token-Renewed": renewedGateToken]))

        _ = await failureOf { try await h.api.get("/items") as Empty }

        #expect(h.credentials.renewedGateTokens == [renewedGateToken])
    }

    @Test("没有这个头、或头是空的，就不动令牌")
    func leavesTheTokenAloneWithoutARenewalHeader() async throws {
        let h = APIHarness(gateToken: fakeGateToken)
        h.transport.stub("GET", "/api/items", .ok())
        h.transport.stub("GET", "/api/empty", .ok(headers: ["X-Gate-Token-Renewed": ""]))

        _ = try await h.api.get("/items") as Empty
        _ = try await h.api.get("/empty") as Empty

        #expect(h.credentials.renewedGateTokens.isEmpty)
    }
}

@Suite("APIClient：日志")
struct APIClientLogTests {
    @Test("记下方法、路径（不含查询串）、状态码与耗时")
    func logsMethodPathStatusAndDuration() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .ok())

        _ = try await h.api.get("/items", query: [URLQueryItem(name: "page", value: "2")]) as Empty

        let entry = try #require(h.log.entries.first)
        #expect(entry.method == "GET")
        #expect(entry.path == "/api/items")
        #expect(entry.status == 200)
        #expect(entry.milliseconds >= 0)
        #expect(h.log.entries.count == 1)
    }

    @Test("日志里没有口令、令牌、请求体与查询串里的东西")
    func logsNeverContainSecrets() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("POST", "/api/gate/knock", .apiFailure(status: 404, message: "接口不存在"))
        h.transport.stub("GET", "/api/search", .ok())

        _ = try? await h.api.post("/gate/knock", body: .json(["secret": fakeSecret])) as Empty
        _ = try await h.api.get("/search", query: [URLQueryItem(name: "token", value: fakeSessionToken)]) as Empty

        let everything = h.log.entries.map { "\($0)" }.joined(separator: "\n")
        for secret in [fakeSecret, fakeGateToken, fakeSessionToken, "secret", "token="] {
            #expect(!everything.contains(secret), "日志里不该出现 \(secret)")
        }
        #expect(h.log.entries.map(\.path) == ["/api/gate/knock", "/api/search"])
    }

    @Test("没收到响应（断网）时状态码记为空")
    func aMissingResponseLogsNoStatus() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/items", .failure(URLError(.notConnectedToInternet)))

        _ = await failureOf { try await h.api.get("/items") as Empty }

        #expect(h.log.entries.first?.status == nil)
        #expect(h.log.entries.first?.path == "/api/items")
    }
}
