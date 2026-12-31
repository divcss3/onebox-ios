import Foundation

/// FileItem 是服务器返回的一个文件；字段名与 Web `types.ts` 一致。
public struct FileItem: Codable, Sendable, Equatable, Identifiable {
    public let id: Int
    /// name 是公开名（6 位随机字符加扩展名），公开地址跟在它后面。
    public let name: String
    /// originalName 是上传时的文件名，只用来展示。
    public let originalName: String
    public let size: Int
    public let contentType: String
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, size
        case originalName = "original_name"
        case contentType = "content_type"
        case createdAt = "created_at"
    }
}

/// FilePage 是一页文件列表，新的在前。
public struct FilePage: Codable, Sendable, Equatable {
    public let items: [FileItem]
    public let hasMore: Bool

    enum CodingKeys: String, CodingKey {
        case items
        case hasMore = "has_more"
    }
}

/// FileContent 是可在线编辑的文本内容；保存时原样覆盖回同一个文件。
public struct FileContent: Codable, Sendable, Equatable {
    public let content: String

    enum CodingKeys: String, CodingKey {
        case content
    }
}
