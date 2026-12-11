import Foundation

/// DateParsing 把服务器给的时间字符串读成 `Date`。
/// 自己按固定的几种写法解析，而不是交给系统的格式化器：写法由后端决定、要稳定，读不懂就返回 nil，不猜。
/// 正则只认 ASCII 数字（`\d` 会放过其他文字里的数字）。
public enum DateParsing {
    /// iso8601 读 ISO 8601 的时间：`2026-11-20T10:00:00Z`、`…+08:00`、带毫秒、或只有日期。
    /// 只有日期时按 UTC 零点算，与浏览器的 `Date` 一致；没有时区的日期时间有歧义，不读。
    public static func iso8601(_ text: String) -> Date? {
        // `Regex` 不是 `Sendable`，放在函数里而不是全局常量；日期解析的调用量下构造它的开销可以忽略。
        let pattern =
            #/([0-9]{4})-([0-9]{2})-([0-9]{2})(?:T([0-9]{2}):([0-9]{2}):([0-9]{2})(?:\.([0-9]{1,9}))?(Z|[+-][0-9]{2}:?[0-9]{2}))?/#
        guard let match = text.wholeMatch(of: pattern) else { return nil }
        let fields = DateFields(
            year: number(match.1), month: number(match.2), day: number(match.3),
            hour: number(match.4), minute: number(match.5), second: number(match.6))
        guard let base = strictDate(fields, calendar: .utc) else { return nil }
        let fraction = match.7.flatMap { Double("0." + $0) } ?? 0
        return base.addingTimeInterval(fraction - Double(offsetSeconds(match.8)))
    }

    /// beijing 读北京时间的墙上时间：`2026-11-20 10:00:00`（也接受 `T` 分隔、不写秒），按 `Asia/Shanghai` 折算，
    /// 与设备所在的时区无关。不存在的日期（2 月 31 日）是 nil，不会悄悄进位到下个月。
    public static func beijing(_ text: String) -> Date? {
        let pattern = #/([0-9]{4})-([0-9]{2})-([0-9]{2})[ T]([0-9]{2}):([0-9]{2})(?::([0-9]{2}))?/#
        guard let match = text.wholeMatch(of: pattern) else { return nil }
        let fields = DateFields(
            year: number(match.1), month: number(match.2), day: number(match.3),
            hour: number(match.4), minute: number(match.5), second: number(match.6))
        return strictDate(fields, calendar: .beijing)
    }
}

private struct DateFields {
    var year = 0
    var month = 1
    var day = 1
    var hour = 0
    var minute = 0
    var second = 0
}

extension Calendar {
    fileprivate static let utc = gregorian(in: TimeZone(secondsFromGMT: 0)!)
    fileprivate static let beijing = gregorian(in: TimeZone(identifier: "Asia/Shanghai")!)

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// number 把正则里捕获到的数字段转成整数；没捕获到（可选的时间部分不存在）当作 0。
private func number(_ part: Substring?) -> Int {
    part.flatMap { Int($0) } ?? 0
}

/// offsetSeconds 把 `Z`、`+08:00`、`-0500` 折成相对 UTC 的秒数；没写就是 0。
private func offsetSeconds(_ text: Substring?) -> Int {
    guard let text, text != "Z" else { return 0 }
    let sign = text.hasPrefix("-") ? -1 : 1
    let digits = text.dropFirst().filter { $0 != ":" }
    return sign * (number(digits.prefix(2)) * 3600 + number(digits.suffix(2)) * 60)
}

/// strictDate 用日历拼出时刻，再读回来核对；对不上说明有字段越界，被日历悄悄进了位。
private func strictDate(_ fields: DateFields, calendar: Calendar) -> Date? {
    let components = DateComponents(
        year: fields.year, month: fields.month, day: fields.day,
        hour: fields.hour, minute: fields.minute, second: fields.second)
    guard let date = calendar.date(from: components) else { return nil }
    let back = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    guard back.year == fields.year, back.month == fields.month, back.day == fields.day,
        back.hour == fields.hour, back.minute == fields.minute, back.second == fields.second
    else { return nil }
    return date
}
