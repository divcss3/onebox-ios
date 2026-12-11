import Foundation

/// HourOption 是下拉里的一个整点。
public struct HourOption: Sendable, Equatable, Identifiable, Hashable {
    public let value: Int
    public let label: String

    public var id: Int { value }
}

/// RewardsSchedule 是定时运行的文字写法，口径对应 Web 的 `schedule.ts`。
public enum RewardsSchedule {
    /// describeCron 把「0 7 * * *」这种每天一次的表达式说成「每天 07:00」；别的写法原样显示，不猜。
    public static func describeCron(_ cron: String) -> String {
        let trimmed = cron.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = trimmed.wholeMatch(of: #/([0-9]{1,2}) ([0-9]{1,2}) \* \* \*/#),
            let minute = Int(match.1), let hour = Int(match.2), minute < 60, hour < 24
        {
            return RewardsMessages.dailyAt(String(format: "%02d:%02d", hour, minute))
        }
        return RewardsMessages.cronDescription(trimmed)
    }

    /// describeWindow 说成「每天 7–9 点之间随机」；时间段按北京时间，卡片上另有说明。
    public static func describeWindow(start: Int, end: Int) -> String {
        RewardsMessages.windowDescription(start: start, end: end)
    }

    /// nextClock 取后端给的北京时间 RFC 3339（`2026-11-25T08:23:41+08:00`）里的钟点，不按设备所在的时区换算，
    /// 与「7–9 点」同一个时区。读不出来返回空串。
    public static func nextClock(_ nextAt: String) -> String {
        guard let match = nextAt.firstMatch(of: #/T([0-9]{2}:[0-9]{2})/#) else { return "" }
        return String(match.1)
    }

    /// hourOptions 列出从 `from` 到 `to`（含）的整点，写成「7 点」，不要分和秒。
    public static func hourOptions(from: Int, to: Int) -> [HourOption] {
        guard from <= to else { return [] }
        return (from...to).map { HourOption(value: $0, label: RewardsMessages.hourLabel($0)) }
    }
}
