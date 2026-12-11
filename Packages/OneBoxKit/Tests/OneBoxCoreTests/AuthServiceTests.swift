import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@Suite("AuthService：我是谁、发验证码、登录、退出")
struct AuthServiceTests {
    private func makeRig(sessionToken: String? = nil) -> (service: AuthService, harness: APIHarness) {
        let harness = APIHarness(gateToken: AuthFixture.gateToken, sessionToken: sessionToken)
        return (AuthService(api: harness.api), harness)
    }

    // MARK: me

    @Test("me：访客是 nil，不是错误；请求带着门禁令牌")
    func guest() async throws {
        let (service, harness) = makeRig()
        harness.transport.stub("GET", "/api/auth/me", .ok(["authenticated": false, "ipv6": false]))
        #expect(try await service.me() == nil)
        let request = try #require(harness.transport.sent.first)
        #expect(request.header("X-Gate-Token") == AuthFixture.gateToken)
        #expect(request.header("Authorization") == nil)
    }

    @Test("me：带着会话令牌时请求头里有它")
    func carriesSession() async throws {
        let (service, harness) = makeRig(sessionToken: AuthFixture.sessionToken)
        harness.transport.stub("GET", "/api/auth/me", .ok(["authenticated": false]))
        _ = try await service.me()
        #expect(harness.transport.sent.first?.header("Authorization") == "Bearer \(AuthFixture.sessionToken)")
    }

    @Test("me：超管；成员带授权；成员零授权；没有 super 字段的老服务器按超管算；内网身份不能退出")
    func identities() async throws {
        let email = AuthFixture.email
        let cases: [(body: JSONValue, expected: Identity)] = [
            (AuthBody.me(isSuper: true), Identity(email: email, canLogout: true, isSuper: true)),
            (
                AuthBody.me(isSuper: false, apps: ["files", "tips"]),
                Identity(email: email, canLogout: true, isSuper: false, apps: ["files", "tips"])
            ),
            (
                AuthBody.me(isSuper: false, apps: []),
                Identity(email: email, canLogout: true, isSuper: false, apps: [])
            ),
            (AuthBody.me(), Identity(email: email, canLogout: true, isSuper: nil)),
            (
                AuthBody.me(canLogout: false, isSuper: true),
                Identity(email: email, canLogout: false, isSuper: true)
            ),
        ]
        for item in cases {
            let (service, harness) = makeRig()
            harness.transport.stub("GET", "/api/auth/me", .ok(item.body))
            #expect(try await service.me() == item.expected)
        }
    }

    @Test("me：已登录却没有邮箱、或数据形状不对，都是看不懂的响应")
    func unrecognised() async {
        let bodies: [JSONValue] = [
            ["authenticated": true],
            ["authenticated": true, "email": ""],
            ["email": "me@example.test"],
            "出错了",
            .null,
        ]
        for body in bodies {
            let (service, harness) = makeRig()
            harness.transport.stub("GET", "/api/auth/me", .ok(body))
            let error = await failureOf { try await service.me() }
            #expect(error.message == Messages.unrecognisedResponse)
        }
    }

    @Test("me：401「请先登录」抛出去，但不触发未授权处理器：认证自己的接口由认证流程自己处理")
    func meUnauthorized() async {
        let (service, harness) = makeRig()
        harness.transport.stub("GET", "/api/auth/me", .apiFailure(status: 401, message: Messages.gateRefused))
        let error = await failureOf { try await service.me() }
        #expect(isGateRefusal(error))
        #expect(harness.unauthorized.count == 0)
    }

    // MARK: send-code

    @Test("sendCode：体是 {\"email\":…}，返回冷却秒数")
    func sendCode() async throws {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/send-code", .ok(["cooldown_seconds": 60]))
        #expect(try await service.sendCode(email: AuthFixture.email) == 60)
        let request = try #require(harness.transport.sent.first)
        #expect(request.bodyText == #"{"email":"\#(AuthFixture.email)"}"#)
        #expect(request.header("Content-Type") == "application/json")
        #expect(request.header("X-Gate-Token") == AuthFixture.gateToken)
    }

    @Test("sendCode：邮箱格式不对，服务器的原话原样交回")
    func sendCodeInvalidEmail() async {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/send-code", .apiFailure(status: 400, message: "请输入有效的邮箱地址"))
        let error = await failureOf { try await service.sendCode(email: "不是邮箱") }
        #expect(error.status == 400)
        #expect(error.message == "请输入有效的邮箱地址")
        #expect(harness.unauthorized.count == 0)
    }

    @Test("sendCode：响应里没有冷却秒数，是看不懂的响应")
    func sendCodeUnrecognised() async {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/send-code", .ok(.null))
        let error = await failureOf { try await service.sendCode(email: AuthFixture.email) }
        #expect(error.message == Messages.unrecognisedResponse)
    }

    // MARK: login

    @Test("login：体是邮箱与验证码；返回身份、会话令牌；身份一定能退出")
    func login() async throws {
        let (service, harness) = makeRig()
        harness.transport.stub(
            "POST", "/api/auth/login",
            .ok([
                "email": .string(AuthFixture.email), "expires_at": 1_799_193_600, "super": true,
                "session_token": .string(AuthFixture.sessionToken),
            ]))

        let result = try await service.login(email: AuthFixture.email, code: AuthFixture.code)
        #expect(result.identity == Identity(email: AuthFixture.email, canLogout: true, isSuper: true))
        #expect(result.sessionToken == AuthFixture.sessionToken)

        let request = try #require(harness.transport.sent.first)
        #expect(request.bodyText == #"{"code":"\#(AuthFixture.code)","email":"\#(AuthFixture.email)"}"#)
        #expect(request.header("X-Gate-Token") == AuthFixture.gateToken)
    }

    @Test("login：成员带着被授权的应用")
    func loginMember() async throws {
        let (service, harness) = makeRig()
        harness.transport.stub(
            "POST", "/api/auth/login",
            .ok([
                "email": .string(AuthFixture.email), "super": false, "apps": ["files"],
                "session_token": .string(AuthFixture.sessionToken),
            ]))
        let result = try await service.login(email: AuthFixture.email, code: AuthFixture.code)
        #expect(result.identity == Identity(email: AuthFixture.email, canLogout: true, isSuper: false, apps: ["files"]))
    }

    @Test("login：没有会话令牌（服务器只在门禁令牌来自请求头时才给）是看不懂的响应，没有令牌就等于没登录")
    func loginWithoutSessionToken() async {
        let bodies: [JSONValue] = [
            ["email": .string(AuthFixture.email), "super": true],
            ["email": .string(AuthFixture.email), "super": true, "session_token": ""],
            ["super": true, "session_token": .string(AuthFixture.sessionToken)],
        ]
        for body in bodies {
            let (service, harness) = makeRig()
            harness.transport.stub("POST", "/api/auth/login", .ok(body))
            let error = await failureOf { try await service.login(email: AuthFixture.email, code: AuthFixture.code) }
            #expect(error.message == Messages.unrecognisedResponse)
        }
    }

    @Test("login：验证码错的那一句 401 原样交回，且不触发未授权处理器")
    func loginWrongCode() async {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/login", .apiFailure(status: 401, message: Messages.wrongCode))
        let error = await failureOf { try await service.login(email: AuthFixture.email, code: "000000") }
        #expect(error.status == 401)
        #expect(error.message == Messages.wrongCode)
        #expect(!isGateRefusal(error))
        #expect(harness.unauthorized.count == 0)
    }

    @Test("login：门禁挡下时的 401「请先登录」也不触发处理器，由调用方判断")
    func loginGateRefused() async {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/login", .apiFailure(status: 401, message: Messages.gateRefused))
        let error = await failureOf { try await service.login(email: AuthFixture.email, code: AuthFixture.code) }
        #expect(isGateRefusal(error))
        #expect(harness.unauthorized.count == 0)
    }

    // MARK: logout

    @Test("logout：POST 一个不带体的请求，带着会话令牌让服务器收掉它")
    func logout() async throws {
        let (service, harness) = makeRig(sessionToken: AuthFixture.sessionToken)
        harness.transport.stub("POST", "/api/auth/logout", .ok(.null))
        try await service.logout()
        let request = try #require(harness.transport.sent.first)
        #expect(request.method == "POST")
        #expect(request.body == nil)
        #expect(request.header("Authorization") == "Bearer \(AuthFixture.sessionToken)")
    }

    @Test("logout：失败照样抛出，也不触发未授权处理器")
    func logoutFailure() async {
        let (service, harness) = makeRig()
        harness.transport.stub("POST", "/api/auth/logout", .apiFailure(status: 401, message: Messages.gateRefused))
        let error = await failureOf { try await service.logout() }
        #expect(isGateRefusal(error))
        #expect(harness.unauthorized.count == 0)
    }
}
