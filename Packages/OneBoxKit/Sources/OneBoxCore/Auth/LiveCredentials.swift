import Synchronization

/// LiveCredentials 是此刻生效的两个令牌，也是 `APIClient` 取凭据的地方。
///
/// 令牌放在内存里，请求线程直接读，不必跳回主线程；每次更换也同步写进钥匙串，所以重启之后接得上。
/// 它不判断「该不该换」，那是 `AuthStore` 的事；它只保证内存与钥匙串说的是同一件事，钥匙串写失败时留在内存里并记一笔日志。
final class LiveCredentials: CredentialSource, Sendable {
    private struct State {
        var gate: GateToken?
        var session: String?
    }

    private let state = Mutex(State())
    private let vault: CredentialVault
    private let log: any AuthLog

    init(vault: CredentialVault, log: any AuthLog) {
        self.vault = vault
        self.log = log
    }

    // MARK: CredentialSource

    func gateToken() async -> String? { state.withLock { $0.gate?.revealed } }

    func sessionToken() async -> String? { state.withLock { $0.session } }

    /// store 收下服务器续期给的新门禁令牌；形状不对的不收，留着旧的。
    func store(renewedGateToken token: String) async {
        guard let renewed = GateToken(token) else { return }
        set(gate: renewed)
        log.record(.gateTokenRenewed)
    }

    // MARK: 给 AuthStore 用

    var gate: GateToken? { state.withLock { $0.gate } }

    var session: String? { state.withLock { $0.session } }

    /// load 用刚从钥匙串读出的内容初始化内存里的令牌，不再写回。
    func load(_ snapshot: CredentialVault.Snapshot) {
        state.withLock { $0 = State(gate: snapshot.gateToken, session: snapshot.sessionToken) }
    }

    func set(gate token: GateToken) {
        state.withLock { $0.gate = token }
        persist(.gateToken) { try vault.save(gateToken: token) }
    }

    /// set 更换会话令牌；nil 表示没有了（退出、失效、换了服务器）。
    func set(session token: String?) {
        state.withLock { $0.session = token }
        persist(.sessionToken) {
            if let token {
                try vault.save(sessionToken: token)
            } else {
                try vault.clearSession()
            }
        }
    }

    /// clearGate 清掉门禁令牌，连同钥匙串里的口令：服务器不认这个口令了。
    func clearGate() {
        state.withLock { $0.gate = nil }
        persist(.gateSecret) { try vault.clearGate() }
    }

    /// clearAll 全部清空，含钥匙串里的口令与服务器地址。
    func clearAll() {
        state.withLock { $0 = State() }
        persist(.gateSecret) { try vault.clearAll() }
    }

    private func persist(_ item: VaultItem, _ work: () throws -> Void) {
        do {
            try work()
        } catch {
            log.record(.vaultWriteFailed(item))
        }
    }
}
