import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@Suite("GateService：敲门")
struct GateServiceTests {
    private let secret = GateSecret(AuthFixture.secret)!

    private struct Rig: Sendable {
        let transport = StubTransport()
        let clock = ManualClock()
        let log = RecordingRequestLog()
        let service: GateService

        init(server: String = AuthFixture.server) {
            let transport = transport
            let clock = clock
            let log = log
            service = GateService(
                server: ServerAddress(server)!, transport: transport, clock: clock, log: log)
        }

        func stubKnock(_ outcome: StubOutcome) {
            transport.stub("POST", "/api/gate/knock", outcome)
        }
    }

    private static func knockBody(token: String = AuthFixture.gateToken, expiresAt: Int = 4_102_444_800) -> String {
        #"{"gate_token":"\#(token)","expires_at":\#(expiresAt)}"#
    }

    /// failure 敲一次门，返回它失败的样子；成功了记为测试失败。
    private func failure(_ rig: Rig, sourceLocation: SourceLocation = #_sourceLocation) async -> KnockFailure? {
        do {
            _ = try await rig.service.knock(secret: secret)
            Issue.record("本该失败，敲门却成功了", sourceLocation: sourceLocation)
        } catch let failure as KnockFailure {
            return failure
        } catch {
            Issue.record("抛出的不是 KnockFailure：\(error)", sourceLocation: sourceLocation)
        }
        return nil
    }

    // MARK: 成功

    @Test("成功：请求是只有一个字段的 JSON、不带任何凭据头；返回令牌与到期时间")
    func success() async throws {
        let rig = Rig()
        rig.stubKnock(.json(Self.knockBody()))

        let token = try await rig.service.knock(secret: secret)
        #expect(token.revealed == AuthFixture.gateToken)
        #expect(token.expiresAt == Date(timeIntervalSince1970: 4_102_444_800))

        let request = try #require(rig.transport.sent.first)
        #expect(rig.transport.sent.count == 1)
        #expect(request.method == "POST")
        #expect(request.url?.absoluteString == "https://box.example.test/api/gate/knock")
        #expect(request.bodyText == #"{"secret":"\#(AuthFixture.secret)"}"#)
        #expect(request.header("Content-Type") == "application/json")
        #expect(request.header("Accept") == "application/json")
        #expect(request.header("X-Gate-Token") == nil)
        #expect(request.header("Authorization") == nil)
        #expect(request.urlRequest.httpShouldHandleCookies == false)
        #expect(request.urlRequest.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test("带端口的内网地址：端口与协议原样落在请求上")
    func lanAddress() async throws {
        let rig = Rig(server: "http://192.0.2.7:18080")
        rig.stubKnock(.json(Self.knockBody()))
        _ = try await rig.service.knock(secret: secret)
        #expect(rig.transport.sent.first?.url?.absoluteString == "http://192.0.2.7:18080/api/gate/knock")
    }

    // MARK: 失败

    @Test("404 不管体是什么都是「口令被拒绝」：服务器对所有失败都回同一个空 404")
    func rejected() async {
        let bodies: [StubOutcome] = [
            .bytes(Data(), status: 404),
            .text("<html>404 page not found</html>", status: 404, contentType: "text/html"),
            .apiFailure(status: 404, message: "接口不存在"),
        ]
        for outcome in bodies {
            let rig = Rig()
            rig.stubKnock(outcome)
            #expect(await failure(rig) == .rejected)
        }
    }

    @Test("429：带上服务器给的等待秒数；没给或看不懂就是 nil")
    func rateLimited() async {
        let cases: [(headers: [String: String], seconds: Int?)] = [
            (["Retry-After": "120"], 120),
            ([:], nil),
            (["Retry-After": "soon"], nil),
            (["Retry-After": "-5"], nil),
            (["Retry-After": "Wed, 21 Oct 2026 07:28:00 GMT"], nil),
        ]
        for item in cases {
            let rig = Rig()
            rig.stubKnock(.apiFailure(status: 429, message: Messages.tooManyRequests, headers: item.headers))
            #expect(await failure(rig) == .rateLimited(retryAfterSeconds: item.seconds))
        }
    }

    @Test("200 却不是约定的形状：都当作「看不懂」，说连不上")
    func unrecognised() async {
        let bodies = [
            "<html>captive portal</html>",
            #"{"gate_token":"abc","expires_at":1}"#,
            #"{"expires_at":4102444800}"#,
            #"{"gate_token":123,"expires_at":4102444800}"#,
            #"{"code":0,"message":"ok","data":{"gate_token":"\#(AuthFixture.gateToken)","expires_at":4102444800}}"#,
            "",
        ]
        for body in bodies {
            let rig = Rig()
            rig.stubKnock(.text(body, status: 200))
            #expect(await failure(rig) == .unreachable(Messages.unrecognisedResponse))
        }
    }

    @Test("别的状态码：按服务不可用说，附上状态码")
    func otherStatuses() async {
        for status in [400, 403, 500, 502, 503] {
            let rig = Rig()
            rig.stubKnock(.text("<html>error</html>", status: status, contentType: "text/html"))
            #expect(await failure(rig) == .unreachable(Messages.serviceUnavailable(status: status)))
        }
    }

    @Test("没收到响应：断网、连不上、证书不对都说网络失败，超时说请求超时")
    func noResponse() async {
        let networkErrors: [URLError.Code] = [.notConnectedToInternet, .cannotConnectToHost, .secureConnectionFailed]
        for code in networkErrors {
            let rig = Rig()
            rig.stubKnock(.failure(URLError(code)))
            #expect(await failure(rig) == .unreachable(Messages.networkFailure))
        }
        let rig = Rig()
        rig.stubKnock(.failure(URLError(.timedOut)))
        #expect(await failure(rig) == .unreachable(Messages.requestTimeout))
    }

    @Test("系统拒绝明文 http：敲门时也说清楚只有 https 域名或内网地址能连")
    func plainHTTPBlockedBySystem() async {
        let rig = Rig()
        rig.stubKnock(.failure(URLError(.appTransportSecurityRequiresSecureConnection)))

        #expect(await failure(rig) == .unreachable(AuthMessages.insecureConnection))
        #expect(AuthMessages.insecureConnection == "连不上：只有 https 域名或内网地址可以连接")
    }

    @Test("一直没回应：到了 30 秒的总时限就放弃，说请求超时")
    func deadline() async throws {
        let rig = Rig()
        rig.stubKnock(.hang)
        let secret = secret
        let task = Task { try await rig.service.knock(secret: secret) }
        #expect(await rig.clock.waitForSleepers())
        await rig.clock.advance(by: Timeouts.request)
        let result = await task.result
        guard case .failure(let error) = result else {
            Issue.record("本该超时，却成功了")
            return
        }
        #expect(error as? KnockFailure == .unreachable(Messages.requestTimeout))
    }

    @Test("调用方取消：抛的是 CancellationError，不是敲门失败")
    func cancelled() async {
        let rig = Rig()
        rig.stubKnock(.hang)
        let secret = secret
        let task = Task { try await rig.service.knock(secret: secret) }
        #expect(await eventually { rig.transport.sent.count == 1 })
        task.cancel()
        let result = await task.result
        guard case .failure(let error) = result else {
            Issue.record("本该被取消，却成功了")
            return
        }
        #expect(error is CancellationError)
    }

    // MARK: 日志

    @Test("请求记录只有方法、路径、状态码；成功、失败与断网各记一条，看不到口令与令牌")
    func requestLog() async throws {
        let rig = Rig()
        rig.stubKnock(.json(Self.knockBody()))
        _ = try await rig.service.knock(secret: secret)

        let rejected = Rig()
        rejected.stubKnock(.bytes(Data(), status: 404))
        _ = await failure(rejected)

        let offline = Rig()
        offline.stubKnock(.failure(URLError(.notConnectedToInternet)))
        _ = await failure(offline)

        let entries = rig.log.entries + rejected.log.entries + offline.log.entries
        #expect(entries.map(\.status) == [200, 404, nil])
        #expect(entries.allSatisfy { $0.method == "POST" && $0.path == "/api/gate/knock" })
        let text = String(describing: entries)
        #expect(!text.contains(AuthFixture.secret))
        #expect(!text.contains(AuthFixture.gateToken))
    }
}
