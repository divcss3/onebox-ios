import Foundation
import OneBoxCore

/// FilesAPI 是文件管理接口的封装，便于测试里替换。
public protocol FilesAPI: Sendable {
    func list(before: Int?) async throws -> FilePage
    func upload(
        fileURL: URL, filename: String, contentType: String, progress: (@Sendable (Double) -> Void)?
    ) async throws -> FileItem
    func remove(name: String) async throws
}

/// LiveFilesAPI 走 `APIClient` 调后端。
public struct LiveFilesAPI: FilesAPI {
    let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func list(before: Int?) async throws -> FilePage {
        if let before {
            return try await client.get("/files", query: [URLQueryItem(name: "before", value: String(before))])
        }
        return try await client.get("/files")
    }

    public func upload(
        fileURL: URL, filename: String, contentType: String, progress: (@Sendable (Double) -> Void)?
    ) async throws -> FileItem {
        var form = MultipartForm()
        form.append(name: "file", filename: filename, contentType: contentType, fileURL: fileURL)
        let bodyFile = FileManager.default.temporaryDirectory.appendingPathComponent(
            "upload-\(UUID().uuidString).multipart")
        try form.writeEncoded(to: bodyFile)
        defer { try? FileManager.default.removeItem(at: bodyFile) }
        return try await client.postUpload(
            "/files", bodyFile: bodyFile, contentType: form.contentType, options: .upload, progress: progress)
    }

    public func remove(name: String) async throws {
        let path = "/files/\(URLEncoding.encode(name))"
        try await client.delete(path)
    }
}
