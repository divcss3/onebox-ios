import Foundation
import OneBoxCore

/// V2exFormat 是 V2EX 时间与数字的写法，逐条对应 Web 的 `format.ts`。
public enum V2exFormat {
    /// relativeTime 把 V2EX 的 Unix 秒写成相对时间；1–24 小时内保留分钟，超过一周写日期。
    public static func relativeTime(_ unixSeconds: Int64, now: Date = Date(), timeZone: TimeZone = .current)
        -> String
    {
        guard unixSeconds > 0 else { return "" }
        let nowMs = now.timeIntervalSince1970 * 1000
        let diff = max(0, nowMs - Double(unixSeconds) * 1000)
        let minutes = Int((diff / 60_000).rounded(.down))
        if minutes < 1 { return "刚刚" }
        if minutes < 60 { return "\(minutes) 分钟前" }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest == 0 ? "\(hours) 小时前" : "\(hours) 小时 \(rest) 分钟前"
        }
        let days = hours / 24
        if days < 7 { return "\(days) 天前" }
        let date = Date(timeIntervalSince1970: TimeInterval(unixSeconds))
        let parts = dateParts(date, timeZone: timeZone)
        return String(format: "%04d-%02d-%02d", parts.year, parts.month, parts.day)
    }

    /// absoluteTime 是精确的本地日期时间（`yyyy-MM-dd HH:mm`），与 Web 的 `formatAbsoluteTime` 一致。
    public static func absoluteTime(_ unixSeconds: Int64, timeZone: TimeZone = .current) -> String {
        guard unixSeconds > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(unixSeconds))
        let parts = dateParts(date, timeZone: timeZone)
        return String(format: "%04d-%02d-%02d %02d:%02d", parts.year, parts.month, parts.day, parts.hour, parts.minute)
    }

    private static func dateParts(_ date: Date, timeZone: TimeZone) -> (
        year: Int, month: Int, day: Int, hour: Int, minute: Int
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return (parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }
}
