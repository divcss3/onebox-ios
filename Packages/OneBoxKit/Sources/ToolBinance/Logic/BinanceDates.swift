import Foundation

/// BinanceDates 是 `YYYY-MM-DD` 日历日的几个小工具，只做纯日历计算、不碰时区：日历上的「今天」以云服务说的那一天（北京日）为准，
/// 不用手机的日期。对应 Web `calendar.ts` 里的 `parseYmd`、`formatYmd`、`daysInMonth` 与 `weekdayIndex`。
enum BinanceDates {
    /// parts 把严格的 `YYYY-MM-DD`（四位年、两位月、两位日，全是半角数字）拆成年月日；写法不对返回 nil。
    /// 月要在 1 到 12、日要在 1 到 31 之间；这一天在那个月里存不存在不管。
    static func parts(_ text: String) -> (year: Int, month: Int, day: Int)? {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") else { return nil }
        guard
            let year = number(bytes, 0..<4), let month = number(bytes, 5..<7), let day = number(bytes, 8..<10),
            (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        return (year, month, day)
    }

    /// monthParts 把周期标签 `YYYY-MM`（月汇总的 `label`）拆成年与月；年的标签（`2026`）与别的写法返回 nil。
    static func monthParts(_ label: String) -> (year: Int, month: Int)? {
        let bytes = Array(label.utf8)
        guard bytes.count == 7, bytes[4] == UInt8(ascii: "-") else { return nil }
        guard let year = number(bytes, 0..<4), let month = number(bytes, 5..<7), (1...12).contains(month) else {
            return nil
        }
        return (year, month)
    }

    /// daysInMonth 是某年某月有几天；月份要先保证在 1 到 12 之间。
    static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    /// format 把年月日写成 `YYYY-MM-DD`：月与日补成两位，年不补（与 Web 的 `formatYmd` 一致）。
    static func format(_ year: Int, _ month: Int, _ day: Int) -> String {
        "\(year)-\(month < 10 ? "0" : "")\(month)-\(day < 10 ? "0" : "")\(day)"
    }

    /// weekdayIndex 是星期几，周一是 0、周日是 6：日历按中国人的习惯从周一排起。月份要先保证在 1 到 12 之间。
    /// 用 Sakamoto 的公式：把一、二月算作上一年的末尾，闰日就落在年底，不必分月份讨论。
    static func weekdayIndex(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let offsets = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
        let shifted = month < 3 ? year - 1 : year
        let total = shifted + shifted / 4 - shifted / 100 + shifted / 400 + offsets[month - 1] + day
        // 余数带着被除数的正负，先补成非负；这样 0 是周日，再挪一位让周一成为 0、周日排到最后。
        let sundayFirst = ((total % 7) + 7) % 7
        return (sundayFirst + 6) % 7
    }

    private static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// number 读 `bytes[range]` 里的半角数字；夹着别的字符返回 nil。
    private static func number(_ bytes: [UInt8], _ range: Range<Int>) -> Int? {
        var result = 0
        for index in range {
            let byte = bytes[index]
            guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
            result = result * 10 + Int(byte - UInt8(ascii: "0"))
        }
        return result
    }
}
