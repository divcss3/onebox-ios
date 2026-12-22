import Foundation
import OneBoxCore

/// SystemLogsPresentation 把日志页上的选项与日志行写成文字，口径对应 Web 的 `logs.ts`。
public enum SystemLogsPresentation {
    public static func rangeTitle(_ range: SystemLogsRange) -> String {
        switch range {
        case .m15: SystemMessages.range15m
        case .h1: SystemMessages.range1h
        case .h6: SystemMessages.range6h
        case .h24: SystemMessages.range24h
        }
    }

    public static func linesTitle(_ lines: Int) -> String {
        switch lines {
        case 100: SystemMessages.lines100
        case 500: SystemMessages.lines500
        case 1000: SystemMessages.lines1000
        default: SystemMessages.lines200
        }
    }

    public static func levelTitle(_ level: SystemLogsLevel) -> String {
        switch level {
        case .all: SystemMessages.levelAll
        case .warn: SystemMessages.levelWarn
        case .error: SystemMessages.levelError
        }
    }

    public static func levelLabel(_ level: SystemLogsEntryLevel) -> String {
        switch level {
        case .info: SystemMessages.levelInfo
        case .warn: SystemMessages.levelWarn
        case .error: SystemMessages.levelError
        }
    }

    /// levelWord 是给读屏软件在颜色之外补的级别词；普通级别不补。
    public static func levelWord(_ level: SystemLogsEntryLevel) -> String? {
        switch level {
        case .error: SystemMessages.levelWordError
        case .warn: SystemMessages.levelWordWarn
        case .info: nil
        }
    }

    /// timestamp 把服务器给的 ISO 时间写成读者时区、精确到秒的时刻；读不懂就原样交回。
    public static func timestamp(_ iso: String, timeZone: TimeZone = .current) -> String {
        guard let date = DateParsing.iso8601(iso) else { return iso }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02d %02d:%02d:%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }

    /// line 与 Web 的 `formatLogLine` 逐字一致：时间 [服务] 级别 内容。
    public static func line(_ entry: SystemLogEntry, timeZone: TimeZone = .current) -> String {
        "\(timestamp(entry.time, timeZone: timeZone)) [\(entry.unit)] \(levelLabel(entry.level)) \(entry.message)"
    }

    public static func copyText(_ entries: [SystemLogEntry], timeZone: TimeZone = .current) -> String {
        entries.map { line($0, timeZone: timeZone) }.joined(separator: "\n")
    }

    /// linesOptions 是行数菜单里的四档；默认 200 在中间。
    public static let linesOptions = [100, 200, 500, 1000]
}
