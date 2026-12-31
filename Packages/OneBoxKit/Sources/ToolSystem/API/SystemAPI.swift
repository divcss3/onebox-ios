import Foundation
import OneBoxCore

/// SystemAPI 是系统管理接口的封装，便于测试里替换。
/// 所有读写都不在这里弹提示：设置的保存失败写在对应输入框下，余额、发送测试的失败写在它们各自的位置，
/// 所以每个调用的失败原话（服务器的话，或网络层的兜底）都原样抛给调用方。
public protocol SystemAPI: Sendable {
    func settings() async throws -> SettingsPayload
    func update(_ change: SettingsChange) async throws -> SettingsPayload
    func balance(group: String) async throws -> BalancePayload
    func test(group: String) async throws -> TestPayload
    func members() async throws -> MembersPayload
    func addMember(email: String, apps: [String]) async throws -> MembersPayload
    func setMemberApps(id: Int, apps: [String]) async throws -> MembersPayload
    func removeMember(id: Int) async throws -> MembersPayload
    func logs(_ query: SystemLogsQuery) async throws -> SystemLogsPayload
    func vps() async throws -> VpsPayload
    func addVpsNode(_ input: VpsNodeInput) async throws -> VpsPayload
    func updateVpsNode(id: Int, _ input: VpsNodeInput) async throws -> VpsPayload
    func removeVpsNode(id: Int) async throws -> VpsPayload
    func switchVpsIngress(nodeID: Int) async throws -> VpsPayload
    func switchVpsEgress(nodeID: Int) async throws -> VpsPayload
}

/// LiveSystemAPI 走 `APIClient` 调后端。
public struct LiveSystemAPI: SystemAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func settings() async throws -> SettingsPayload {
        try await client.get("/system/settings")
    }

    /// update 只提交写到的项（见 `SettingsChange`），回的是设置的新全貌：页面不用再读一次。
    public func update(_ change: SettingsChange) async throws -> SettingsPayload {
        try await client.put("/system/settings", body: try .json(change))
    }

    public func balance(group: String) async throws -> BalancePayload {
        try await client.get("/system/balance/\(URLEncoding.encode(group))")
    }

    /// test 让服务器真发一条测试消息；没发成不是接口出错，原因在回答的 `message` 里。没有请求体，与 Web 一样。
    public func test(group: String) async throws -> TestPayload {
        try await client.post("/system/test/\(URLEncoding.encode(group))")
    }

    /// members 读成员名单；开发连上游时本机没有名单，回 409 与说明（见 `MembersViewModel`）。
    public func members() async throws -> MembersPayload {
        try await client.get("/system/members")
    }

    /// addMember 添加一个成员，回的是名单的新全貌。
    public func addMember(email: String, apps: [String]) async throws -> MembersPayload {
        try await client.post("/system/members", body: try .json(MemberCreation(email: email, apps: apps)))
    }

    /// setMemberApps 整体替换一个成员的授权；路径只用编号，邮箱不放进地址。
    public func setMemberApps(id: Int, apps: [String]) async throws -> MembersPayload {
        try await client.put("/system/members/\(id)", body: try .json(MemberGrant(apps: apps)))
    }

    public func removeMember(id: Int) async throws -> MembersPayload {
        try await client.delete("/system/members/\(id)")
    }

    private enum Path {
        static let logs = "/system/logs"
    }

    /// logs 读本机白名单服务的最近日志；查询条件都走查询串，关键词不放进路径。
    public func logs(_ query: SystemLogsQuery) async throws -> SystemLogsPayload {
        try await client.get(Path.logs, query: query.queryItems)
    }

    private enum VpsPath {
        static let root = "/system/vps"
        static let nodes = "/system/vps/nodes"
        static let ingress = "/system/vps/ingress"
        static let egress = "/system/vps/egress"
    }

    public func vps() async throws -> VpsPayload {
        try await client.get(VpsPath.root)
    }

    public func addVpsNode(_ input: VpsNodeInput) async throws -> VpsPayload {
        try await client.post(VpsPath.nodes, body: try .json(input))
    }

    public func updateVpsNode(id: Int, _ input: VpsNodeInput) async throws -> VpsPayload {
        try await client.put("\(VpsPath.nodes)/\(id)", body: try .json(input))
    }

    public func removeVpsNode(id: Int) async throws -> VpsPayload {
        try await client.delete("\(VpsPath.nodes)/\(id)")
    }

    public func switchVpsIngress(nodeID: Int) async throws -> VpsPayload {
        try await client.post(VpsPath.ingress, body: try .json(VpsSwitchBody(nodeID: nodeID)))
    }

    public func switchVpsEgress(nodeID: Int) async throws -> VpsPayload {
        try await client.post(VpsPath.egress, body: try .json(VpsSwitchBody(nodeID: nodeID)))
    }
}
