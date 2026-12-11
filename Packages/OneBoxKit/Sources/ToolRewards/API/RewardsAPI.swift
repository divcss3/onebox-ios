import Foundation
import OneBoxCore

/// RewardsAPI 是微软积分接口的封装，便于测试里替换。
/// 读总览的失败由页面就地展示；写操作（运行、停止、应用变更）的失败原话由调用方经 `ToolContext.perform` 弹提示；
/// 账号与定时的保存失败写在各自的表单里，原话由表单展示。
public protocol RewardsAPI: Sendable {
    func overview() async throws -> Overview
    /// run 开始一次运行；`accountIndex` 为空表示全部账号。
    func run(accountIndex: Int?) async throws
    func stop() async throws
    func apply() async throws
    /// createAccount 新增一个账号，回的是服务器存下的样子（还没有积分与运行统计）。
    func createAccount(_ input: AccountInput) async throws -> Account
    /// accountSecrets 读一个账号的密码、两步验证密钥与代理密码：只在打开编辑表单时读一次，总览里没有。
    func accountSecrets(index: Int) async throws -> AccountSecrets
    func updateAccount(index: Int, _ input: AccountInput) async throws -> Account
    func deleteAccount(index: Int) async throws
    func saveSchedule(_ input: ScheduleInput) async throws -> Schedule
    /// logs 读最近 200 条日志，按服务器给的顺序（从旧到新）；失败由日志页就地展示。
    func logs() async throws -> [LogEntry]
}

/// LiveRewardsAPI 走 `APIClient` 调后端。
public struct LiveRewardsAPI: RewardsAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func overview() async throws -> Overview {
        try await client.get("/rewards/overview")
    }

    /// run 的请求体与 Web 一致：全部账号是 `{}`，只跑一个是 `{"account_index":N}`。
    public func run(accountIndex: Int?) async throws {
        try await client.post("/rewards/run", body: try .json(RunRequest(accountIndex: accountIndex)))
    }

    public func stop() async throws {
        try await client.post("/rewards/stop", body: try .json(EmptyBody()))
    }

    public func apply() async throws {
        try await client.post("/rewards/apply", body: try .json(EmptyBody()))
    }

    public func createAccount(_ input: AccountInput) async throws -> Account {
        try await client.post("/rewards/accounts", body: try .json(input))
    }

    public func accountSecrets(index: Int) async throws -> AccountSecrets {
        try await client.get("/rewards/accounts/\(index)/secrets")
    }

    public func updateAccount(index: Int, _ input: AccountInput) async throws -> Account {
        try await client.put("/rewards/accounts/\(index)", body: try .json(input))
    }

    public func deleteAccount(index: Int) async throws {
        try await client.delete("/rewards/accounts/\(index)")
    }

    public func saveSchedule(_ input: ScheduleInput) async throws -> Schedule {
        try await client.put("/rewards/schedule", body: try .json(input))
    }

    /// logs 的条数与级别与 Web 一致：最近 200 条、`info` 及以上（不含 `debug`）。
    public func logs() async throws -> [LogEntry] {
        let response: LogsResponse = try await client.get(
            "/rewards/logs",
            query: [URLQueryItem(name: "limit", value: "200"), URLQueryItem(name: "level", value: "info")])
        return response.logs
    }
}

/// RunRequest 是开始运行的请求体。
struct RunRequest: Encodable, Equatable {
    let accountIndex: Int?

    enum CodingKeys: String, CodingKey {
        case accountIndex = "account_index"
    }
}

/// EmptyBody 编码成 `{}`：停止与应用变更没有参数，但 Web 发的是一个空对象，这里保持一致。
struct EmptyBody: Encodable, Equatable {}
