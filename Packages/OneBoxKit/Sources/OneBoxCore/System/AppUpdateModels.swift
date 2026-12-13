import Foundation

/// AppUpdateLink 是 `POST /api/system/ios/link` 的回答：在 Safari 里打开的安装页地址。
public struct AppUpdateLink: Decodable, Equatable, Sendable {
    public let url: String
    public let expiresAt: String

    public init(url: String, expiresAt: String) {
        self.url = url
        self.expiresAt = expiresAt
    }

    private enum CodingKeys: String, CodingKey {
        case url
        case expiresAt = "expires_at"
    }
}
