/// CredentialSource 是 `APIClient` 取凭据的地方：每次请求前现读，所以令牌更换（登录、续期、退出）后立即生效。
/// 真实实现是认证状态机（`AuthStore`），测试里用 `StubCredentials`。
public protocol CredentialSource: Sendable {
    /// gateToken 是门禁令牌，请求头 `X-Gate-Token` 的值；还没敲过门就是 nil。
    func gateToken() async -> String?

    /// sessionToken 是会话令牌，请求头 `Authorization: Bearer …` 里的值；没登录就是 nil。
    func sessionToken() async -> String?

    /// store 保存服务器在响应头 `X-Gate-Token-Renewed` 里给的新门禁令牌（滑动续期）。
    func store(renewedGateToken token: String) async
}
