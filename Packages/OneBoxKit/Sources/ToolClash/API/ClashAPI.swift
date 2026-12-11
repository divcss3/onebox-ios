import Foundation
import OneBoxCore

/// ClashAPI 是 Clash 接口的封装，便于测试里替换。
/// 读状态失败交给界面就地展示（Clash 连不上不是失败，那是状态里的 `online: false`）；
/// 五个写操作的失败原话（「这个代理组里没有这个节点。」「连不上 Clash 的控制接口……」）由调用方经 `ToolContext.perform` 弹提示。
public protocol ClashAPI: Sendable {
    func state() async throws -> ClashState
    func setMode(_ mode: ClashMode) async throws
    func select(group: String, node: String) async throws
    func unpin(group: String) async throws
    func test(group: String) async throws -> ClashTestResult
    func refreshSubscription() async throws -> ClashSubscriptionResult
}

/// LiveClashAPI 走 `APIClient` 调后端。
public struct LiveClashAPI: ClashAPI {
    /// refreshTimeout 是「更新订阅」的总时限：直连不通时服务器会再经代理试一次，最长要四十几秒，所以比默认的请求时限放宽。
    /// 与 Web 的 `REFRESH_TIMEOUT_MS` 一致。
    static let refreshTimeout: Duration = .seconds(60)

    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func state() async throws -> ClashState {
        try await client.get("/clash/state")
    }

    public func setMode(_ mode: ClashMode) async throws {
        try await client.put("/clash/mode", body: try .json(ModeBody(mode: mode.rawValue)))
    }

    /// select 在代理组里选节点；Fallback 与 URLTest 组里这是「钉住」。
    public func select(group: String, node: String) async throws {
        try await client.put("/clash/select", body: try .json(SelectBody(group: group, node: node)))
    }

    /// unpin 取消钉住，让 Fallback 与 URLTest 组回到自动选择。
    public func unpin(group: String) async throws {
        try await client.post("/clash/unpin", body: try .json(GroupBody(group: group)))
    }

    /// test 给组里所有成员测速；各节点的延迟要到下一次读状态时才看得到。
    public func test(group: String) async throws -> ClashTestResult {
        try await client.post("/clash/test", body: try .json(GroupBody(group: group)))
    }

    /// refreshSubscription 让服务器立刻拉一次订阅并交给 mihomo；拉不到时服务器会说明原因。没有请求体，与 Web 一样。
    public func refreshSubscription() async throws -> ClashSubscriptionResult {
        try await client.post("/clash/subscription/refresh", options: RequestOptions(timeout: Self.refreshTimeout))
    }
}

private struct ModeBody: Encodable { let mode: String }
private struct GroupBody: Encodable { let group: String }
private struct SelectBody: Encodable {
    let group: String
    let node: String
}
