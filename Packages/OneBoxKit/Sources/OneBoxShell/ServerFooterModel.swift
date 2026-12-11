import Observation
import OneBoxCore

/// ServerFooterModel 是「更多」页页脚里的两项读数：服务器版本（`/healthz`）与这次连接是不是走 IPv6（`/api/auth/me`）。
/// 两项都只是点缀：取不到就留空，不弹提示，也不触发全局的未授权处理（认证流程自己会发现会话失效）。
@MainActor
@Observable
public final class ServerFooterModel {
    /// serverVersion 是服务器的构建版本；还没取到或取不到是 nil。
    public private(set) var serverVersion: String?
    /// viaIPv6 表示这次连接走的是 IPv6：服务器按客户端地址判断。
    public private(set) var viaIPv6 = false

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    /// load 重新问两项读数；每次打开面板问一次。某一项取不到，就保留它原来的值。
    public func load() async {
        async let version = Self.fetchVersion(api)
        async let ipv6 = Self.fetchIPv6(api)
        let (fetchedVersion, fetchedIPv6) = await (version, ipv6)
        if let fetchedVersion { serverVersion = fetchedVersion }
        if let fetchedIPv6 { viaIPv6 = fetchedIPv6 }
    }

    /// summary 是页脚的一行字：App 版本在前；取到了服务器版本就接在后面。
    public func summary(appVersion: String) -> String {
        guard let serverVersion else { return "App \(appVersion)" }
        return "App \(appVersion) · 服务器 \(serverVersion)"
    }

    /// healthPath 是健康检查的路径，在 `/api` 之外。
    static let healthPath = "/healthz"

    private struct Health: Decodable, Sendable {
        let version: String?

        private enum CodingKeys: String, CodingKey { case version }
    }

    private struct MeFlags: Decodable, Sendable {
        let ipv6: Bool?

        private enum CodingKeys: String, CodingKey { case ipv6 }
    }

    private nonisolated static let quiet = RequestOptions(skipUnauthorizedHandler: true)

    private nonisolated static func fetchVersion(_ api: APIClient) async -> String? {
        // 健康检查在 `/api` 之外；门禁令牌头照常带上，没有它线上的 Caddy 会直接断开连接。
        let options = RequestOptions(skipUnauthorizedHandler: true, outsideAPI: true)
        let health: Health? = try? await api.get(healthPath, options: options)
        return health?.version
    }

    private nonisolated static func fetchIPv6(_ api: APIClient) async -> Bool? {
        let flags: MeFlags? = try? await api.get("/auth/me", options: quiet)
        return flags.map { $0.ipv6 == true }
    }
}
