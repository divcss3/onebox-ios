import Foundation

/// FixtureReply 是路由器对一个请求的回答，传输层照它回放。
public enum FixtureReply: Sendable, Equatable {
    /// body 是一次性的响应。
    case body(status: Int, data: Data, contentType: String, delay: Duration)
    /// frames 是事件流：每一帧是 `.sse` 文件里以空行结尾的一段，依次送出，之后连接保持打开。
    case frames(status: Int, frames: [Data], delay: Duration)
    /// failure 是请求直接失败（超时、断网）。
    case failure(URLError.Code, delay: Duration)
}

/// FixtureRouter 按路由表回放夹具目录里的文件。它只认「夹具根目录的 URL」，所以单元测试、夹具模式的 App
/// 与界面测试读的是同一份文件。
public struct FixtureRouter: Sendable {
    /// notFoundBody 是没有路由命中时的响应体，格式与真服务器的失败信封一致。
    public static let notFoundBody = Data(#"{"code":404,"message":"接口不存在","data":null}"#.utf8)

    private let table: RouteTable
    private let scenario: String?
    private let files: [String: Data]

    /// init 读 `root/routes.json` 与它引用的全部文件；任何一个读不到都抛 `FixtureError`，不留到回放时。
    /// 场景名只决定哪些路由生效，不要求路由表里有这个场景。
    public init(root: URL, scenario: String? = nil) throws {
        let tableURL = root.appendingPathComponent("routes.json")
        let data: Data
        do {
            data = try Data(contentsOf: tableURL)
        } catch {
            throw FixtureError.unreadableTable("读不到 \(tableURL.path)")
        }
        let table = try RouteTable(data: data)
        var files: [String: Data] = [:]
        for route in table.routes {
            guard let name = route.file, files[name] == nil else { continue }
            guard let bytes = try? Data(contentsOf: root.appendingPathComponent(name)) else {
                throw FixtureError.missingFile(route: route.description, file: name)
            }
            files[name] = bytes
        }
        self.table = table
        self.scenario = scenario
        self.files = files
    }

    /// reply 回答一个请求；`path` 不含查询串。没有路由命中回 404 失败信封。
    /// `headers` 与 `body` 只用来判断路由的条件（`when`），没有条件的路由不看它们。
    public func reply(
        method: String, path: String, headers: [String: String] = [:], body: Data? = nil, query: String? = nil
    ) -> FixtureReply {
        guard
            let route = table.match(
                method: method, path: path, scenario: scenario, headers: headers, body: body, query: query)
        else {
            return .body(status: 404, data: Self.notFoundBody, contentType: "application/json", delay: .zero)
        }
        if let failure = route.failure {
            return .failure(failure.urlError, delay: route.delay)
        }
        let data = route.file.flatMap { files[$0] } ?? Data()
        if route.file?.hasSuffix(".sse") == true {
            return .frames(status: route.status, frames: Self.frames(of: data), delay: route.delay)
        }
        return .body(
            status: route.status, data: data, contentType: Self.contentType(of: route.file), delay: route.delay)
    }

    /// contentType 按文件后缀给类型：视频与图片用对应的类型（视频边下边播要靠它认 MP4），其余沿用 JSON。
    private static func contentType(of file: String?) -> String {
        let ext = (file ?? "").lowercased().split(separator: ".").last.map { String($0) }
        switch ext {
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "webp": return "image/webp"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        default: return "application/json"
        }
    }

    /// frames 把 `.sse` 文本按空行切成帧，每帧补回结尾的空行；换行统一成 `\n`。
    static func frames(of data: Data) -> [Data] {
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        return text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .newlines) }
            .filter { !$0.isEmpty }
            .map { Data(($0 + "\n\n").utf8) }
    }
}
