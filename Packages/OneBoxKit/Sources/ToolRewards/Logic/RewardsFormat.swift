import Foundation
import OneBoxCore

/// RewardsFormat 是积分、时长与代理地址的写法，口径逐条对应 Web 的 `format.ts`。
public enum RewardsFormat {
    /// points 写成「12,345」（千分位）；还不知道时是破折号，别让 nil 显示成 0。
    public static func points(_ value: Int?) -> String {
        guard let value else { return Format.noFigure }
        return grouped(value)
    }

    /// gain 写成「+35」；0 就写 0，负数带负号，不知道是破折号。
    public static func gain(_ value: Int?) -> String {
        guard let value else { return Format.noFigure }
        return value > 0 ? "+\(grouped(value))" : grouped(value)
    }

    /// elapsed 写两个时刻之间过了多久；缺一个、读不懂或顺序不对就返回空串，由调用方决定要不要显示。
    public static func elapsed(from startISO: String, to endISO: String) -> String {
        guard let start = DateParsing.iso8601(startISO), let end = DateParsing.iso8601(endISO), end >= start else {
            return ""
        }
        return Format.duration(end.timeIntervalSince(start))
    }

    /// isToday 说这个时刻是不是在 `now` 所在的日期里（按 `timeZone` 的日历）；读不出时间就当不是，让页面用更保守的说法。
    public static func isToday(
        _ iso: String, now: Date = Date(), timeZone: TimeZone = .current
    ) -> Bool {
        guard let moment = DateParsing.iso8601(iso) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.isDate(moment, inSameDayAs: now)
    }

    /// proxyLabel 写成「127.0.0.1:8080」：代理地址去掉协议头，再接上端口。
    public static func proxyLabel(url: String, port: Int) -> String {
        let host = url.replacing(#/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//#, with: "")
        return "\(host):\(port)"
    }

    /// grouped 是英文的千分位写法（`toLocaleString('en-US')`）：与设备的语言设置无关，两个客户端写出同一串字。
    private static func grouped(_ value: Int) -> String {
        let digits = String(value.magnitude)
        var result = ""
        for (offset, character) in digits.reversed().enumerated() {
            if offset > 0, offset % 3 == 0 { result.append(",") }
            result.append(character)
        }
        return (value < 0 ? "-" : "") + String(result.reversed())
    }
}
