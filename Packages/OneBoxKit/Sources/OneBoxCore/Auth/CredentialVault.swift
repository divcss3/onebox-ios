import Foundation

/// CredentialVault 把认证要记住的几样东西放到该放的地方：机密进钥匙串，服务器地址进 `UserDefaults`。
///
/// 只放能让下次启动直接接着用的东西：敲门口令（门禁令牌过期或被换时要重新敲门）、门禁令牌、会话令牌，和服务器地址。
/// 邮箱、验证码不放：登录后邮箱由服务器说了算（`/api/auth/me`），验证码用完即弃。
///
/// 这里没有任何状态，每次都现读现写，所以状态机（`AuthStore`）与它之间不会出现「两份真相」。
public struct CredentialVault: Sendable {
    /// Snapshot 是某一刻读到的全部凭据。
    public struct Snapshot: Sendable, Equatable {
        public var server: ServerAddress?
        public var secret: GateSecret?
        public var gateToken: GateToken?
        public var sessionToken: String?
        /// failedReads 是钥匙串读不出来的项数（读不出来的当作没有，数目留给日志用）；形状不对的内容不算读取失败。
        public var failedReads = 0

        public init(
            server: ServerAddress? = nil, secret: GateSecret? = nil, gateToken: GateToken? = nil,
            sessionToken: String? = nil, failedReads: Int = 0
        ) {
            self.server = server
            self.secret = secret
            self.gateToken = gateToken
            self.sessionToken = sessionToken
            self.failedReads = failedReads
        }
    }

    /// Key 是钥匙串里三项机密的名字。
    enum Key {
        static let gateSecret = "gate_secret"
        static let gateToken = "gate_token"
        static let sessionToken = "session_token"
    }

    private let secrets: any SecretStore
    private let servers: any ServerAddressStore

    public init(secrets: any SecretStore, servers: any ServerAddressStore) {
        self.secrets = secrets
        self.servers = servers
    }

    /// load 读出现在存着的全部凭据。读不出来或写坏了的项当作没有：最坏结果是让用户重新连一次，不让应用起不来。
    public func load() -> Snapshot {
        var failed = 0
        func text(_ key: String) -> String? {
            do {
                return try secrets.read(key)
            } catch {
                failed += 1
                return nil
            }
        }
        let secret = text(Key.gateSecret).flatMap { GateSecret($0) }
        let gateToken = text(Key.gateToken).flatMap { GateToken($0) }
        let session = text(Key.sessionToken)
        return Snapshot(
            server: servers.read(), secret: secret, gateToken: gateToken, sessionToken: session,
            failedReads: failed)
    }

    public func save(server: ServerAddress) {
        servers.write(server)
    }

    public func save(secret: GateSecret) throws {
        try secrets.write(secret.revealed, for: Key.gateSecret)
    }

    public func save(gateToken: GateToken) throws {
        try secrets.write(gateToken.revealed, for: Key.gateToken)
    }

    public func save(sessionToken: String) throws {
        try secrets.write(sessionToken, for: Key.sessionToken)
    }

    /// clearSession 只清会话令牌：退出登录，或服务器说会话已经失效。口令与门禁令牌还有用，不动。
    public func clearSession() throws {
        try secrets.remove(Key.sessionToken)
    }

    /// clearGate 清口令与门禁令牌：服务器不认这个口令了（换过口令）。服务器地址与会话令牌不动，
    /// 用户补一个新口令后，如果会话还有效就不必再登录一次。
    public func clearGate() throws {
        try secrets.remove(Key.gateSecret)
        try secrets.remove(Key.gateToken)
    }

    /// clearAll 全部清空，含服务器地址：用户选了「忘记这台服务器」。
    public func clearAll() throws {
        try secrets.remove(Key.sessionToken)
        try secrets.remove(Key.gateToken)
        try secrets.remove(Key.gateSecret)
        servers.write(nil)
    }
}
