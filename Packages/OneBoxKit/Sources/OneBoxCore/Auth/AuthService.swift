import Foundation

/// LoginResult 是登录成功交回来的东西：谁，和他的会话令牌。
public struct LoginResult: Sendable, Equatable {
    public let identity: Identity
    /// sessionToken 之后每个请求都放在 `Authorization: Bearer` 里；只在这里出现一次，由调用方存进钥匙串。
    public let sessionToken: String
}

/// AuthService 是认证的四个接口：我是谁、要验证码、登录、退出。
///
/// 它们都带 `skipUnauthorizedHandler`：这几个接口的 401 由认证流程自己判断（比如「没登录」就是 `me` 的正常答案之一），
/// 不能再回头触发一遍「未授权」的处理。
public struct AuthService: Sendable {
    /// Path 是四个接口的路径（`/api` 之后的部分），`scripts/ios-contract.test.mjs` 守着它们与 Web、后端一致。
    private enum Path {
        static let me = "/auth/me"
        static let sendCode = "/auth/send-code"
        static let login = "/auth/login"
        static let logout = "/auth/logout"
    }

    private static let options = RequestOptions(skipUnauthorizedHandler: true)

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    /// me 问服务器现在登录的是谁；游客是正常情况，返回 nil 而不是错误。
    public func me() async throws -> Identity? {
        let data: MeData = try await api.get(Path.me, options: Self.options)
        guard data.authenticated else { return nil }
        guard let email = data.email, !email.isEmpty else { throw Self.unrecognised }
        // 没写 can_logout 就当作能退出：退出接口总是成功，多给一个按钮不会出错。
        return Identity(email: email, canLogout: data.canLogout ?? true, isSuper: data.isSuper, apps: data.apps)
    }

    /// sendCode 让服务器把验证码发到邮箱，返回再次索取前要等的秒数。
    /// 邮箱格式正确时服务器总是答 200，不说邮箱在不在名单里；格式不对是 400，话原样交回。
    public func sendCode(email: String) async throws -> Int {
        let data: SendCodeData = try await api.post(
            Path.sendCode, body: try RequestBody.json(SendCodeBody(email: email)), options: Self.options)
        return data.cooldownSeconds
    }

    /// login 用验证码换会话。码错、过期、用过、邮箱不在名单里都是同一句 401（`Messages.wrongCode`）。
    public func login(email: String, code: String) async throws -> LoginResult {
        let data: LoginData = try await api.post(
            Path.login, body: try RequestBody.json(LoginBody(email: email, code: code)), options: Self.options)
        // 服务器只在门禁令牌来自请求头时才给会话令牌；没有它，这次登录对 App 就等于没登录。
        guard !data.email.isEmpty, let token = data.sessionToken, !token.isEmpty else { throw Self.unrecognised }
        let identity = Identity(email: data.email, canLogout: true, isSuper: data.isSuper, apps: data.apps)
        return LoginResult(identity: identity, sessionToken: token)
    }

    /// logout 让服务器收掉请求里带着的会话。它总是成功；调用方即使失败也该继续清掉本机的会话令牌。
    public func logout() async throws {
        try await api.post(Path.logout, options: Self.options)
    }

    private static let unrecognised = ApiError(status: 200, code: 0, message: Messages.unrecognisedResponse)
}

private struct MeData: Decodable {
    let authenticated: Bool
    let email: String?
    let canLogout: Bool?
    let isSuper: Bool?
    let apps: [String]?

    private enum CodingKeys: String, CodingKey {
        case authenticated, email, apps
        case canLogout = "can_logout"
        case isSuper = "super"
    }
}

private struct SendCodeBody: Encodable {
    let email: String
}

private struct SendCodeData: Decodable {
    let cooldownSeconds: Int

    private enum CodingKeys: String, CodingKey { case cooldownSeconds = "cooldown_seconds" }
}

private struct LoginBody: Encodable {
    let email: String
    let code: String
}

private struct LoginData: Decodable {
    let email: String
    let isSuper: Bool?
    let apps: [String]?
    let sessionToken: String?

    private enum CodingKeys: String, CodingKey {
        case email, apps
        case isSuper = "super"
        case sessionToken = "session_token"
    }
}
