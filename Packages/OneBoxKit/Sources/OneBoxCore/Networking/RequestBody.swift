import Foundation

/// RequestBody 是编码好的请求体字节加上它的类型；没有体就两项都是 nil。
/// 与 Web 的 `http.ts` 同口径：JSON 带 `application/json`；二进制原样发，没给类型就按字节流；
/// 多段表单的类型（含分隔串）由表单自己决定。
public struct RequestBody: Sendable {
    public let data: Data?
    public let contentType: String?

    public init(data: Data?, contentType: String?) {
        self.data = data
        self.contentType = contentType
    }

    /// none 是没有体：不带 `Content-Type`，也不设 `httpBody`。
    public static let none = RequestBody(data: nil, contentType: nil)

    /// json 把值编码成 JSON 体。键按字母序排，输出稳定，测试与排查都好认；斜杠不转义，路径与网址保持原样。
    public static func json<Value: Encodable>(_ value: Value) throws -> RequestBody {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return RequestBody(data: try encoder.encode(value), contentType: "application/json")
    }

    /// bytes 原样发送二进制（视频分片、要识别的图片）；没给类型就按 `application/octet-stream`。
    public static func bytes(_ data: Data, contentType: String? = nil) -> RequestBody {
        RequestBody(data: data, contentType: contentType ?? "application/octet-stream")
    }

    /// multipart 发送多段表单。
    public static func multipart(_ form: MultipartForm) -> RequestBody {
        RequestBody(data: form.encoded(), contentType: form.contentType)
    }
}

/// MultipartForm 是 `multipart/form-data` 表单。分隔串由表单自己带，类型头必须与它一起发，
/// 所以 `RequestBody.multipart` 把两者一并交出去；调用方不要手写 `Content-Type`。
public struct MultipartForm: Sendable {
    /// Part 是表单里的一段：普通字段没有文件名与类型，文件有。
    public struct Part: Sendable {
        public let name: String
        public let filename: String?
        public let contentType: String?
        /// payload 是字段内容；文件段用磁盘上的 URL，编码时不整段读进内存。
        public let payload: Payload

        public enum Payload: Sendable {
            case bytes(Data)
            case file(URL)
        }
    }

    /// boundary 是分隔串；默认每个表单随机一个，保证不会与内容撞上。
    public let boundary: String
    public private(set) var parts: [Part] = []

    public init(boundary: String = "OneBox-" + UUID().uuidString) {
        self.boundary = boundary
    }

    /// contentType 是请求头 `Content-Type` 的值。
    public var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    /// append 追加一个普通文本字段。
    public mutating func append(name: String, value: String) {
        parts.append(Part(name: name, filename: nil, contentType: nil, payload: .bytes(Data(value.utf8))))
    }

    /// append 追加一个小文件（字节已在内存里，测试或很小的文件用）。
    public mutating func append(name: String, filename: String, contentType: String, data: Data) {
        parts.append(
            Part(name: name, filename: filename, contentType: contentType, payload: .bytes(data)))
    }

    /// append 追加磁盘上的文件，编码时按块复制，不把整个文件读进内存。
    public mutating func append(name: String, filename: String, contentType: String, fileURL: URL) {
        parts.append(
            Part(name: name, filename: filename, contentType: contentType, payload: .file(fileURL)))
    }

    /// encoded 按 RFC 7578 拼出整个体，每一行以 CRLF 结尾。
    func encoded() -> Data {
        var body = Data()
        try? writeParts(to: &body)
        return body
    }

    /// writeEncoded 把整个表单写到磁盘上的文件，文件段从源路径流式复制。
    public func writeEncoded(to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        var buffer = Data()
        try writeParts(to: &buffer, fileHandle: handle)
        if !buffer.isEmpty { try handle.write(contentsOf: buffer) }
    }

    private func writeParts(to body: inout Data, fileHandle: FileHandle? = nil) throws {
        let chunkSize = 65_536
        for part in parts {
            body.append(Data("--\(boundary)\r\n".utf8))
            var disposition = "Content-Disposition: form-data; name=\"\(Self.escape(part.name))\""
            if let filename = part.filename { disposition += "; filename=\"\(Self.escape(filename))\"" }
            body.append(Data((disposition + "\r\n").utf8))
            if let contentType = part.contentType { body.append(Data("Content-Type: \(contentType)\r\n".utf8)) }
            body.append(Data("\r\n".utf8))
            if let fileHandle {
                try flush(&body, to: fileHandle)
                try appendPayload(of: part, chunkSize: chunkSize, to: fileHandle)
            } else {
                try appendPayload(of: part, into: &body)
            }
            body.append(Data("\r\n".utf8))
            if let fileHandle { try flush(&body, to: fileHandle) }
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        if let fileHandle { try flush(&body, to: fileHandle) }
    }

    private func appendPayload(of part: Part, into body: inout Data) throws {
        switch part.payload {
        case .bytes(let data): body.append(data)
        case .file(let url): body.append(try Data(contentsOf: url))
        }
    }

    private func appendPayload(of part: Part, chunkSize: Int, to handle: FileHandle) throws {
        switch part.payload {
        case .bytes(let data):
            try handle.write(contentsOf: data)
        case .file(let url):
            let source = try FileHandle(forReadingFrom: url)
            defer { try? source.close() }
            while true {
                let chunk = try source.read(upToCount: chunkSize) ?? Data()
                if chunk.isEmpty { break }
                try handle.write(contentsOf: chunk)
            }
        }
    }

    private func flush(_ buffer: inout Data, to handle: FileHandle) throws {
        guard !buffer.isEmpty else { return }
        try handle.write(contentsOf: buffer)
        buffer.removeAll(keepingCapacity: true)
    }

    /// escape 按浏览器的做法转义头里的引号与换行，否则文件名里的 `"` 会把头截断。
    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "%22")
            .replacingOccurrences(of: "\r", with: "%0D")
            .replacingOccurrences(of: "\n", with: "%0A")
    }
}

/// URLEncoding 把不可信的文本编码成 URL 的一部分。只放过未保留字符（字母、数字、`-._~`），其余一律百分号编码：
/// 宁可多编码，服务器解码后得到的仍是原文；少编码一个 `/` 或 `+` 就会换了意思。
public enum URLEncoding {
    private static let unreserved: CharacterSet = {
        var set = CharacterSet()
        set.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return set
    }()

    /// encode 编码路径里的一段（文件名、名称）或查询串里的名字与值：`/`、`?`、`#`、`%` 不会漏进去，
    /// 空格写 `%20`，`+` 写 `%2B`（服务器会把裸的 `+` 当成空格）。
    public static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }
}
