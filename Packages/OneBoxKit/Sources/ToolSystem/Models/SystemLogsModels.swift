import Foundation

/// SystemLogs 是「日志」面板的固定规则，数值与 Web 的 logs.ts、后端的 logs.go 一致。
public enum SystemLogs {
    public static let defaultLines = 200
    public static let maxLines = 1000
    public static let autoRefreshInterval: Duration = .seconds(5)
}

/// SystemLogsUnit 是允许查看的本机 systemd 服务白名单；服务端只认这四个，页面也只列这四个。
public enum SystemLogsUnit: String, Sendable, Equatable, CaseIterable, Identifiable, Decodable {
    case onebox
    case oneboxBinance = "onebox-binance"
    case oneboxEgress = "onebox-egress"
    case mihomo

    public var id: String { rawValue }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SystemLogsUnit(rawValue: raw) ?? .onebox
    }
}

/// SystemLogsRange 是时间范围的白名单键名，服务端把它翻成固定的 journalctl --since。
public enum SystemLogsRange: String, Sendable, Equatable, CaseIterable, Identifiable, Decodable {
    case m15 = "15m"
    case h1 = "1h"
    case h6 = "6h"
    case h24 = "24h"

    public var id: String { rawValue }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SystemLogsRange(rawValue: raw) ?? .h1
    }
}

/// SystemLogsLevel 是查询的级别筛选：全部、WARN 及以上、ERROR 及以上。
public enum SystemLogsLevel: String, Sendable, Equatable, CaseIterable, Identifiable, Decodable {
    case all
    case warn
    case error

    public var id: String { rawValue }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SystemLogsLevel(rawValue: raw) ?? .all
    }
}

/// SystemLogsEntryLevel 是日志行自己的级别；服务器将来多出别的词时按普通信息对待，不整份读不出来。
public enum SystemLogsEntryLevel: String, Sendable, Equatable, Decodable {
    case info
    case warn
    case error

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = SystemLogsEntryLevel(rawValue: raw) ?? .info
    }
}

/// SystemLogsQuery 是一次查询的条件；默认与 Web 一致：onebox、最近 1 小时、200 行、全部级别。
public struct SystemLogsQuery: Sendable, Equatable {
    public var unit: SystemLogsUnit
    public var range: SystemLogsRange
    public var lines: Int
    public var keyword: String
    public var level: SystemLogsLevel

    public init(
        unit: SystemLogsUnit = .onebox, range: SystemLogsRange = .h1, lines: Int = SystemLogs.defaultLines,
        keyword: String = "", level: SystemLogsLevel = .all
    ) {
        self.unit = unit
        self.range = range
        self.lines = lines
        self.keyword = keyword
        self.level = level
    }

    /// queryItems 按 Web 的顺序拼查询串，空关键词不放进去。
    public var queryItems: [URLQueryItem] {
        var items = [
            URLQueryItem(name: "unit", value: unit.rawValue),
            URLQueryItem(name: "range", value: range.rawValue),
            URLQueryItem(name: "lines", value: String(lines)),
            URLQueryItem(name: "level", value: level.rawValue),
        ]
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            items.append(URLQueryItem(name: "keyword", value: trimmed))
        }
        return items
    }
}

/// SystemLogEntry 是一行日志：时间、所属服务、级别与已遮挡敏感字段的内容。
public struct SystemLogEntry: Sendable, Equatable, Decodable {
    public let time: String
    public let unit: String
    public let level: SystemLogsEntryLevel
    public let message: String

    enum CodingKeys: String, CodingKey {
        case time, unit, level, message
    }
}

/// SystemLogsPayload 是 `GET /api/system/logs` 的回答：条件回显、最新在前的日志行，以及是否因长度限制被截断。
public struct SystemLogsPayload: Sendable, Equatable, Decodable {
    public let unit: SystemLogsUnit
    public let range: SystemLogsRange
    public let lines: Int
    public let keyword: String
    public let level: SystemLogsLevel
    public let entries: [SystemLogEntry]
    public let truncated: Bool
    public let checkedAt: String

    enum CodingKeys: String, CodingKey {
        case unit, range, lines, keyword, level, entries, truncated
        case checkedAt = "checked_at"
    }
}
