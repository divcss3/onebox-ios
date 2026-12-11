import Foundation
import OneBoxCore

/// FixtureError 说明夹具为什么不能用：路由表写错了，或者它引用的文件不存在。
/// 夹具是测试与夹具模式的地基，出了问题要在装配时就大声报出来，而不是回放到一半才发现。
public enum FixtureError: Error, Equatable, CustomStringConvertible {
    case unreadableTable(String)
    case invalidRoute(index: Int, reason: String)
    case missingFile(route: String, file: String)

    public var description: String {
        switch self {
        case .unreadableTable(let reason): "夹具路由表读不了：\(reason)"
        case .invalidRoute(let index, let reason): "夹具路由表第 \(index + 1) 条不合法：\(reason)"
        case .missingFile(let route, let file): "夹具路由 \(route) 引用的文件不存在：\(file)"
        }
    }
}

/// RouteFailure 是路由不回话、直接让请求失败的方式。
public enum RouteFailure: String, Sendable, Equatable {
    /// timeout 是请求超时。
    case timeout
    /// offline 是网络不通。
    case offline

    /// urlError 是传输层该抛出的错误。
    public var urlError: URLError.Code {
        switch self {
        case .timeout: .timedOut
        case .offline: .notConnectedToInternet
        }
    }
}

/// RouteCondition 是路由生效要满足的附加条件，写在路由表的 `when` 里：请求头逐字等于给定的值、请求体或查询串里含有一段文字。
/// 同一个 `when` 里写的几条要同时满足。登录与否由请求头里的会话令牌决定、敲门对不对由请求体里的口令决定，
/// 所以夹具要能按它们分别回话；路径与方法相同的路由写在前后，条件不满足就落到后面那条。
public struct RouteCondition: Sendable, Equatable {
    /// headers 是要满足的请求头：名字已转成小写，值要逐字相等。
    public let headers: [String: String]
    /// bodyContains 是请求体（按 UTF-8 读）里要出现的文字。
    public let bodyContains: String?
    /// queryContains 是 URL 查询串（`?` 后面，不含 `?`）里要出现的文字。
    public let queryContains: String?

    /// isMet 判断一个请求满不满足；`headers` 的名字不分大小写。
    func isMet(headers requestHeaders: [String: String], body: Data?, query: String?) -> Bool {
        let lowered = Dictionary(
            requestHeaders.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
        for (name, value) in headers where lowered[name] != value { return false }
        if let bodyContains {
            guard let body, String(decoding: body, as: UTF8.self).contains(bodyContains) else { return false }
        }
        if let queryContains {
            guard let query, query.contains(queryContains) else { return false }
        }
        return true
    }
}

/// Route 是路由表里的一条：什么请求（方法与路径模式，可再加上请求头与体的条件）回什么（文件与状态码，或一个失败）。
public struct Route: Sendable, Equatable, CustomStringConvertible {
    /// Segment 是路径模式里的一段。
    enum Segment: Sendable, Equatable {
        case literal(String)
        /// parameter 是 `:name`：恰好匹配一段，名字只是给人看的。
        case parameter(String)
        /// rest 是 `*`：匹配剩下的所有段（含零段），只能放在最后。
        case rest
    }

    /// method 是大写的 HTTP 方法；`*` 匹配任意方法。
    public let method: String
    /// path 是写在路由表里的路径模式原文。
    public let path: String
    /// file 是回放的文件，相对夹具根目录；回失败的路由没有文件。
    public let file: String?
    public let status: Int
    /// delay 是回话前先等多久，用来看加载中的样子。
    public let delay: Duration
    /// scenario 不为空时，这条路由只在夹具场景恰好是它时生效，并且优先于没有场景的路由。
    public let scenario: String?
    public let failure: RouteFailure?
    /// condition 不为空时，请求还要满足它，这条路由才算命中。
    public let condition: RouteCondition?

    let segments: [Segment]

    /// description 是写进错误信息里的样子，如 `GET /api/auth/me`。
    public var description: String { "\(method) \(path)" }

    /// matches 判断一个请求是不是这条路由的；`path` 不含查询串。
    func matches(
        method requestMethod: String, path requestPath: String, headers: [String: String], body: Data?,
        query: String?
    ) -> Bool {
        guard method == "*" || method == requestMethod.uppercased() else { return false }
        if let condition, !condition.isMet(headers: headers, body: body, query: query) { return false }
        return matchesPath(requestPath)
    }

    private func matchesPath(_ requestPath: String) -> Bool {
        let parts = Self.split(requestPath)
        for (index, segment) in segments.enumerated() {
            switch segment {
            case .rest:
                return true
            case .parameter:
                guard index < parts.count else { return false }
            case .literal(let text):
                guard index < parts.count, parts[index] == text else { return false }
            }
        }
        return parts.count == segments.count
    }

    static func split(_ path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    static func parse(path: String) throws -> [Segment] {
        guard path.hasPrefix("/") else { throw FixtureError.invalidRoute(index: -1, reason: "路径要以 / 开头：\(path)") }
        let parts = split(path)
        return try parts.enumerated().map { index, part in
            if part == "*" {
                guard index == parts.count - 1 else {
                    throw FixtureError.invalidRoute(index: -1, reason: "* 只能放在路径的最后：\(path)")
                }
                return .rest
            }
            if part.hasPrefix(":") {
                guard part.count > 1 else { throw FixtureError.invalidRoute(index: -1, reason: "参数段缺名字：\(path)") }
                return .parameter(String(part.dropFirst()))
            }
            return .literal(part)
        }
    }
}

/// RouteTable 是 `routes.json` 解析出的路由表。匹配规则：夹具场景给定时，该场景的路由先于没有场景的路由；
/// 同一组里写在前面的先匹配，所以具体的路径要写在带 `:name` 与 `*` 的前面，带条件（`when`）的要写在没有条件的前面。
public struct RouteTable: Sendable {
    public let routes: [Route]

    private struct Document: Decodable {
        let routes: [Entry]
    }

    private struct Entry: Decodable {
        let method: String
        let path: String
        let file: String?
        let status: Int?
        let delayMilliseconds: Int?
        let scenario: String?
        let failure: String?
        let when: JSONValue?

        enum CodingKeys: String, CodingKey {
            case method, path, file, status, scenario, failure, when
            case delayMilliseconds = "delay_ms"
        }
    }

    /// init 解析路由表的 JSON：`{"routes":[{"method":"GET","path":"/api/x","file":"x.json"}, …]}`。
    /// 状态码缺省 200，延迟缺省 0；每条路由要么有 `file`，要么有 `failure`；`when` 是可选的条件，见 `RouteCondition`。
    public init(data: Data) throws {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw FixtureError.unreadableTable(String(describing: error))
        }
        routes = try document.routes.enumerated().map { index, entry in
            do {
                return try Self.route(from: entry)
            } catch FixtureError.invalidRoute(_, let reason) {
                throw FixtureError.invalidRoute(index: index, reason: reason)
            }
        }
    }

    /// match 找请求对应的路由；没有就是 nil（回放时翻成 404）。`headers` 与 `body` 只用来判断路由的条件，名字不分大小写。
    public func match(
        method: String, path: String, scenario: String? = nil, headers: [String: String] = [:], body: Data? = nil,
        query: String? = nil
    ) -> Route? {
        if let scenario,
            let hit = routes.first(where: {
                $0.scenario == scenario
                    && $0.matches(method: method, path: path, headers: headers, body: body, query: query)
            })
        {
            return hit
        }
        return routes.first {
            $0.scenario == nil && $0.matches(method: method, path: path, headers: headers, body: body, query: query)
        }
    }

    private static let methods: Set<String> = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "*"]

    private static func route(from entry: Entry) throws -> Route {
        let method = entry.method.uppercased()
        guard methods.contains(method) else {
            throw FixtureError.invalidRoute(index: -1, reason: "不认识的方法：\(entry.method)")
        }
        let segments = try Route.parse(path: entry.path)
        let failure: RouteFailure?
        if let text = entry.failure {
            guard let parsed = RouteFailure(rawValue: text) else {
                throw FixtureError.invalidRoute(index: -1, reason: "不认识的失败方式：\(text)")
            }
            failure = parsed
        } else {
            failure = nil
        }
        guard (entry.file != nil) != (failure != nil) else {
            throw FixtureError.invalidRoute(index: -1, reason: "file 与 failure 必须恰好写一个：\(method) \(entry.path)")
        }
        let status = entry.status ?? 200
        guard (100..<600).contains(status) else {
            throw FixtureError.invalidRoute(index: -1, reason: "状态码不合法：\(status)")
        }
        let delay = entry.delayMilliseconds ?? 0
        guard delay >= 0 else { throw FixtureError.invalidRoute(index: -1, reason: "延迟不能是负数：\(delay)") }
        return Route(
            method: method, path: entry.path, file: entry.file, status: status, delay: .milliseconds(delay),
            scenario: entry.scenario, failure: failure, condition: try condition(from: entry.when),
            segments: segments)
    }

    /// condition 把 `when` 解成条件。夹具是测试的地基，写错一个键不能悄悄变成「没有条件」，所以不认识的键、空条件、类型不对都报错。
    private static func condition(from value: JSONValue?) throws -> RouteCondition? {
        guard let value else { return nil }
        guard case .object(let fields) = value else {
            throw FixtureError.invalidRoute(index: -1, reason: "when 要是对象")
        }
        guard !fields.isEmpty else {
            throw FixtureError.invalidRoute(
                index: -1, reason: "when 里至少写一个条件（header、body_contains 或 query_contains）")
        }
        let headerShape = "header 要是 {头名: 值} 形式的非空对象，值都得是文字"
        var headers: [String: String] = [:]
        var bodyContains: String?
        var queryContains: String?
        for (key, field) in fields.sorted(by: { $0.key < $1.key }) {
            switch key {
            case "header":
                guard case .object(let pairs) = field, !pairs.isEmpty else {
                    throw FixtureError.invalidRoute(index: -1, reason: headerShape)
                }
                for (name, pair) in pairs {
                    guard case .string(let text) = pair else {
                        throw FixtureError.invalidRoute(index: -1, reason: headerShape)
                    }
                    headers[name.lowercased()] = text
                }
            case "body_contains":
                guard case .string(let text) = field else {
                    throw FixtureError.invalidRoute(index: -1, reason: "body_contains 要是文字")
                }
                guard !text.isEmpty else {
                    throw FixtureError.invalidRoute(index: -1, reason: "body_contains 不能是空的")
                }
                bodyContains = text
            case "query_contains":
                guard case .string(let text) = field else {
                    throw FixtureError.invalidRoute(index: -1, reason: "query_contains 要是文字")
                }
                guard !text.isEmpty else {
                    throw FixtureError.invalidRoute(index: -1, reason: "query_contains 不能是空的")
                }
                queryContains = text
            default:
                throw FixtureError.invalidRoute(index: -1, reason: "不认识的条件：\(key)")
            }
        }
        return RouteCondition(headers: headers, bodyContains: bodyContains, queryContains: queryContains)
    }
}
