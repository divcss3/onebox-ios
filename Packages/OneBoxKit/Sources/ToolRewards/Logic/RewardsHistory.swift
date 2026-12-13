import Foundation
import OneBoxCore

/// RewardsHistory 是最近的错误与日志行的写法，口径逐条对应 Web 的 `RewardsView.vue` 与 `LogPanel.vue`。
public enum RewardsHistory {
    /// tag 是一条日志的名字：优先写标题，其次平台，最后是账号；空串（不是空白）才算没有。
    public static func tag(of entry: LogEntry) -> String {
        if !entry.title.isEmpty { return entry.title }
        if !entry.platform.isEmpty { return entry.platform }
        return entry.user
    }

    /// errorHeader 是「最近的错误」里一条的标题行：时间 · 名字。
    public static func errorHeader(_ entry: LogEntry, timeZone: TimeZone = .current) -> String {
        "\(Format.dateTime(entry.ts, timeZone: timeZone)) · \(tag(of: entry))"
    }

    /// logLine 是日志页里的一行：时间 [名字] 内容。
    public static func logLine(_ entry: LogEntry, timeZone: TimeZone = .current) -> String {
        "\(Format.dateTime(entry.ts, timeZone: timeZone)) [\(tag(of: entry))] \(entry.message)"
    }

    /// logTone 决定日志一行的颜色：错误红、警告琥珀，其余是次要色。
    public static func logTone(_ level: String) -> RewardsTone {
        switch level {
        case "error": .danger
        case "warn": .warning
        default: .muted
        }
    }

    /// levelWord 是旁白里补的级别词；平常的级别不补。
    public static func levelWord(_ level: String) -> String? {
        switch level {
        case "error": RewardsMessages.levelError
        case "warn": RewardsMessages.levelWarn
        default: nil
        }
    }
}
