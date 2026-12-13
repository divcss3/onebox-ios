import Foundation

/// AppUpdateService 取 iOS 应用安装页链接，只有超级管理员能调用。
public struct AppUpdateService: Sendable {
    /// Path 是安装链接接口（`/api` 之后的部分）。
    private enum Path {
        static let link = "/system/ios/link"
    }

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    /// installLink 向服务器要一条短期的 OTA 安装页地址。
    public func installLink() async throws -> AppUpdateLink {
        try await api.post(Path.link)
    }
}
