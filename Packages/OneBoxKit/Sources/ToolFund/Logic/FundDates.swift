import Foundation

/// FundDates 是 `YYYY-MM-DD` 日历日的几个小工具，只做纯日历计算、不碰时区：基金的「今天」以服务器给的为准，不用手机的日期。
/// 对应 Web 的 `dates.ts`。
enum FundDates {
    /// strictParts 把严格的 `YYYY-MM-DD`（四位年、两位月、两位日，全是半角数字）拆成年月日；写法不对返回 nil。
    /// 只管写法，不管这一天在日历上存不存在。
    static func strictParts(_ text: String) -> (year: Int, month: Int, day: Int)? {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            var result = 0
            for index in range {
                let byte = bytes[index]
                guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
                result = result * 10 + Int(byte - UInt8(ascii: "0"))
            }
            return result
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10) else { return nil }
        return (year, month, day)
    }

    /// isLeapYear 按格里历的闰年规则。
    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// daysInMonth 是某年某月有几天；月份要先保证在 1 到 12 之间。
    static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    // MARK: 服务器给的日期

    /// format 把年月日写成 `YYYY-MM-DD`：月与日补成两位，年不补（与 Web 的 `formatYmd` 一致）。
    static func format(_ year: Int, _ month: Int, _ day: Int) -> String {
        "\(year)-\(month < 10 ? "0" : "")\(month)-\(day < 10 ? "0" : "")\(day)"
    }

    /// isBefore 按日历顺序比较两个 `YYYY-MM-DD`：位数相同的数字串，字典序就是日历顺序。
    static func isBefore(_ lhs: String, _ rhs: String) -> Bool { lhs < rhs }

    /// weekday 是星期几：0 是周日，6 是周六（与 JavaScript 的 `getUTCDay` 一致）；写法不对返回 nil。
    static func weekday(_ ymd: String) -> Int? {
        guard let parts = strictParts(ymd) else { return nil }
        // 1970-01-01 是周四，所以从那天起的天数加 4 再对 7 取余；先加 7 避开负数的余数。
        return ((daysFromCivil(parts.year, parts.month, parts.day) % 7) + 7 + 4) % 7
    }

    /// addingDays 在日历上加减天数，只做日期的加减、不碰时区；写法不对返回 nil。
    static func addingDays(_ ymd: String, _ days: Int) -> String? {
        guard let parts = strictParts(ymd) else { return nil }
        let civil = civilFromDays(daysFromCivil(parts.year, parts.month, parts.day) + days)
        return format(civil.year, civil.month, civil.day)
    }

    /// yearStart 是这一年的一月一日；写法不对返回 nil。
    static func yearStart(_ ymd: String) -> String? {
        guard let parts = strictParts(ymd) else { return nil }
        return format(parts.year, 1, 1)
    }

    /// daysFromCivil 是从 1970-01-01 起的天数（之前为负）。算法来自 Howard Hinnant 的 `days_from_civil`：
    /// 把一年从三月算起，闰日就落在年底，不用分月份讨论。
    private static func daysFromCivil(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let shifted = month <= 2 ? year - 1 : year
        let era = (shifted >= 0 ? shifted : shifted - 399) / 400
        let yearOfEra = shifted - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// civilFromDays 是 `daysFromCivil` 的反函数。
    private static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = days + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }
}
