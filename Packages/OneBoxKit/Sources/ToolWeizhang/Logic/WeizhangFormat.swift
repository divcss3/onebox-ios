import Foundation
import OneBoxCore

/// WeizhangTone 是状态徽标的色调：对应 Web `format.ts` 的 `Tone`。
public enum WeizhangTone: Sendable, Equatable {
    case warning
    case danger
    case success
    case muted
}

/// WeizhangStatusLook 是一个状态对用户怎么说：文字加色调。
public struct WeizhangStatusLook: Sendable, Equatable {
    public let label: String
    public let tone: WeizhangTone
}

/// WeizhangFormat 是举报列表上的判断与写法，逐条对应 Web 的 `modules/weizhang/format.ts`。
public enum WeizhangFormat {
    /// clockSkew 是本机时钟可能比服务器慢一点：差这么多以内，也当作到点了。
    static let clockSkew: TimeInterval = 60

    /// recordFieldKeys 是查询举报记录要用的资料项：token 加两项只为查询而填的凭据。与服务器的 `recordsMissing` 是同一份清单。
    static let recordFieldKeys = ["token", "query_id_card", "query_token"]

    /// describeStatus 说一条举报的状态：本地举报的四个状态，加上上游给已收下的举报的三个状态码（`0`、`3`、`4`）。
    /// 服务器今后加了新状态也原样显示，不至于空白。
    public static func describeStatus(_ status: String) -> WeizhangStatusLook {
        switch status {
        case "scheduled": WeizhangStatusLook(label: WeizhangMessages.statusScheduled, tone: .muted)
        case "submitting": WeizhangStatusLook(label: WeizhangMessages.statusSubmitting, tone: .warning)
        case "failed": WeizhangStatusLook(label: WeizhangMessages.statusFailed, tone: .danger)
        case "submitted": WeizhangStatusLook(label: WeizhangMessages.statusSubmitted, tone: .success)
        case "0": WeizhangStatusLook(label: WeizhangMessages.statusAccepting, tone: .warning)
        case "3": WeizhangStatusLook(label: WeizhangMessages.statusPassed, tone: .success)
        case "4": WeizhangStatusLook(label: WeizhangMessages.statusRejected, tone: .danger)
        default: WeizhangStatusLook(label: status, tone: .muted)
        }
    }

    /// nextAttemptAt 是后台下一次会提交这条举报的时刻（原样返回服务器给的那一个）。
    /// 服务器要等约定的提交时刻和重试时刻都过了才处理它，所以取较晚的：失败后排队等重试的举报，该显示重试的时刻，而不是早已过去的原定时刻。
    public static func nextAttemptAt(submitAt: String, nextTryAt: String?) -> String {
        guard let retry = nextTryAt, !retry.isEmpty else { return submitAt }
        guard let retryDate = DateParsing.iso8601(retry), let submitDate = DateParsing.iso8601(submitAt) else {
            return submitAt
        }
        return retryDate > submitDate ? retry : submitAt
    }

    public static func nextAttemptAt(_ report: WeizhangReport) -> String {
        nextAttemptAt(submitAt: report.submitAt, nextTryAt: report.nextTryAt)
    }

    /// looksSubmitted 判断一条举报从待提交的列表里消失了，多半是提交成功了吗：提交成功的举报不再属于待提交，列表里不会留下它；
    /// 看见它正在提交、或约定的提交时刻已到（两次查看之间服务器就提交完了），消失就是这个原因。
    /// 其余的（时刻还早的、已失败的）不会自己消失，那是在别处被删了。
    public static func looksSubmitted(_ report: WeizhangReport, now: Date = Date()) -> Bool {
        if report.status == .submitting { return true }
        guard report.status == .scheduled, let due = DateParsing.iso8601(nextAttemptAt(report)) else { return false }
        return due <= now.addingTimeInterval(clockSkew)
    }

    /// canQueryRecords 说举报人资料里查询举报记录要的几项都填了吗：没填齐就不去问上游。
    public static func canQueryRecords(_ fields: [WeizhangProfileField]) -> Bool {
        recordFieldKeys.allSatisfy { key in
            fields.contains { $0.key == key && !trimmed($0.value).isEmpty }
        }
    }

    /// missingCount 是资料里提交举报必填、却还没填的有几项。
    public static func missingCount(_ fields: [WeizhangProfileField]) -> Int {
        fields.filter { !$0.optional && trimmed($0.value).isEmpty }.count
    }

    /// degrees 写一个度数，最多六位小数、末尾不补零：和行车记录仪画面上印的写法一致，核对时一眼对得上。
    /// 对应 Web 的 `formatDegrees`。
    public static func degrees(_ value: Double) -> String {
        // JavaScript 的 `Math.round` 把正好在两个整数正中间的数往大的一边取，Swift 的 `rounded()` 是远离零，两者在负数上不同。
        let rounded = ((value * 1e6) + 0.5).rounded(.down) / 1e6
        var text = String(format: "%.6f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// videoTime 写视频里的时刻：`1:05.5`，一小时以上是 `1:02:05.5`。取到十分之一秒、向下取整，不会显示出比视频更长的时间。
    /// 对应 Web 的 `formatVideoTime`。
    public static func videoTime(_ seconds: Double) -> String {
        let safe = seconds.isFinite ? max(0, seconds) : 0
        // 加一个极小的数：12.3 × 10 在浮点里可能是 122.99999999999999。
        let tenths = Int((safe * 10 + 1e-6).rounded(.down))
        let hours = tenths / 36_000
        let minutes = tenths / 600 % 60
        let rest = "\(pad(tenths / 10 % 60)).\(tenths % 10)"
        return hours > 0 ? "\(hours):\(pad(minutes)):\(rest)" : "\(minutes):\(rest)"
    }

    /// span 写一段时间的长度：`11.5 秒`，整数不带 `.0`。对应 Web 的 `formatSpan`。
    public static func span(_ seconds: Double) -> String {
        let safe = seconds.isFinite ? max(0, seconds) : 0
        // 与 JavaScript 的 `Math.round` 一样，正好在中间的数往大的一边取。
        let tenths = (safe * 10 + 0.5).rounded(.down)
        let whole = Int(tenths) / 10
        let fraction = Int(tenths) % 10
        return fraction == 0 ? "\(whole) 秒" : "\(whole).\(fraction) 秒"
    }

    /// isIllegalTime 说一段文字是不是 `2026-11-20 10:00:00` 这样的、真实存在的时刻（前后的空白不算）。
    /// 对应 Web 的 `isIllegalTime`；日期按公历直接核对，不借某个时区的夏令时。
    public static func isIllegalTime(_ text: String) -> Bool {
        let characters = Array(trimmed(text))
        // 每一位是数字还是分隔符都是定死的；只认 ASCII 数字，全角数字不算。
        let shape = Array("dddd-dd-dd dd:dd:dd")
        guard characters.count == shape.count else { return false }
        var numbers: [Int] = []
        var digits = ""
        for (index, character) in characters.enumerated() {
            if shape[index] == "d" {
                guard let value = character.asciiValue, (48...57).contains(value) else { return false }
                digits.append(character)
            } else {
                guard character == shape[index] else { return false }
                numbers.append(Int(digits) ?? 0)
                digits = ""
            }
        }
        numbers.append(Int(digits) ?? 0)
        let (year, month, day, hour, minute, second) = (
            numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5]
        )
        // 浏览器的 `Date` 把 0 到 99 年当成 1900 年代，对不上就是不合法；这里照同样的口径拒掉。
        guard year >= 100, hour < 24, minute < 60, second < 60 else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = DateComponents(year: year, month: month, day: day)
        // 2026-02-30 会被悄悄进位成 3 月 2 日，对不上就是不存在的日期。
        guard let date = calendar.date(from: parts) else { return false }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        return back.year == year && back.month == month && back.day == day
    }

    /// coordinates 写 `22.543100, 114.057900`：六位小数约 0.1 米。对应 Web 的 `formatCoordinates`；
    /// (0, 0) 表示没有定位置，返回空串，详情里不占一行。
    public static func coordinates(lat: Double, lng: Double) -> String {
        if lat == 0 && lng == 0 { return "" }
        return String(format: "%.6f, %.6f", lat, lng)
    }

    /// markTime 把一个 UTC 毫秒时刻写成北京时间 `2026-11-20 10:00:00`，毫秒舍去，与设备所在的时区无关。
    /// 对应 Web 的 `formatMarkTime`；超出日期范围的数是空串。
    public static func markTime(epochMs: Int) -> String {
        guard abs(epochMs) < 8_640_000_000_000_000 else { return "" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
        let seconds = Int((Double(epochMs) / 1000).rounded(.down))
        let date = Date(timeIntervalSince1970: TimeInterval(seconds))
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
            let hour = parts.hour, let minute = parts.minute, let second = parts.second
        else { return "" }
        return "\(year)-\(pad(month))-\(pad(day)) \(pad(hour)):\(pad(minute)):\(pad(second))"
    }

    private static func pad(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
