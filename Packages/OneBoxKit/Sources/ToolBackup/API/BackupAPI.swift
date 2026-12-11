import Foundation
import OneBoxCore

/// BackupAPI 是异地备份接口的封装，便于测试里替换。
/// 读失败交给界面就地展示；三个写操作的失败原话（没填客户端、Google 拒绝、已经在备份）由调用方经 `ToolContext.perform` 弹提示。
public protocol BackupAPI: Sendable {
    func status() async throws -> BackupStatus
    func authorize() async throws -> DeviceAuthorization
    func disconnect() async throws
    func run() async throws
}

/// LiveBackupAPI 走 `APIClient` 调后端。
public struct LiveBackupAPI: BackupAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func status() async throws -> BackupStatus {
        try await client.get("/backup/status")
    }

    /// authorize 向 Google 要一个设备码；请求体与 Web 一样是 `{}`。
    public func authorize() async throws -> DeviceAuthorization {
        try await client.post("/backup/authorize", body: try .json(EmptyBody()))
    }

    public func disconnect() async throws {
        try await client.delete("/backup/authorization")
    }

    /// run 只是登记「立即备份」并叫醒后台循环，真正的进度靠 `status` 里的 `running`；响应里的 `started` 不需要读。
    public func run() async throws {
        try await client.post("/backup/run", body: try .json(EmptyBody()))
    }
}

/// EmptyBody 编码成 `{}`。
private struct EmptyBody: Encodable {}
