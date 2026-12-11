import Foundation
import Testing

@testable import ToolBinance

struct BinanceDatesTests {
    @Test("严格的 YYYY-MM-DD 才读得出来，年月日各自拆开")
    func partsOfAWellFormedDate() throws {
        let parts = try #require(BinanceDates.parts("2026-12-08"))
        #expect(parts.year == 2026 && parts.month == 12 && parts.day == 8)
        let edge = try #require(BinanceDates.parts("0999-01-31"))
        #expect(edge.year == 999 && edge.month == 1 && edge.day == 31)
    }

    @Test(
        "写法不对的一律是 nil：位数、分隔符、空白、全角数字、月与日越界",
        arguments: [
            "", "2026-12-8", "2026/12/08", "2026-12/08", "2026-12x08", "2026-12-08 ", " 2026-12-08", "２０２６-12-08",
            "2026-13-01", "2026-00-10", "2026-12-00", "2026-12-32", "abcd-ef-gh", "2026-12", "20261208", "+026-12-08",
            // 比 `9` 大的字符（字母、冒号）按码点算会被当成大于九的「数字」，年和日里不能放过。
            "20a6-12-08", "2026-12-0:",
        ])
    func malformedDatesAreRejected(_ text: String) {
        #expect(BinanceDates.parts(text) == nil)
    }

    @Test("周期标签 YYYY-MM 拆成年与月；年的标签与别的写法不是月")
    func monthLabels() throws {
        let parts = try #require(BinanceDates.monthParts("2026-11"))
        #expect(parts.year == 2026 && parts.month == 11)
        for bad in ["", "2026", "2026-1", "2026-13", "2026-00", "2026-11-05", "２０２６-11", "total", "20a6-11"] {
            #expect(BinanceDates.monthParts(bad) == nil, "\(bad) 不是月标签")
        }
    }

    @Test("日期写成 YYYY-MM-DD：月与日补成两位，年不补")
    func formatting() {
        #expect(BinanceDates.format(2026, 1, 5) == "2026-01-05")
        #expect(BinanceDates.format(2026, 12, 31) == "2026-12-31")
        #expect(BinanceDates.format(999, 1, 1) == "999-01-01")
    }

    /// 与系统的格里历逐日对照：1970 到 2100 年的每一天都要一致，闰年的 2 月与世纪年也在其中（2000 闰、2100 不闰）。
    @Test("每月几天、星期几，与系统的格里历在 1970 到 2100 年的每一天都一致")
    func agreesWithFoundationOnEveryDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        var date = try #require(calendar.date(from: DateComponents(year: 1970, month: 1, day: 1)))
        let end = try #require(calendar.date(from: DateComponents(year: 2100, month: 12, day: 31)))

        var wrongWeekdays: [String] = []
        var wrongLengths: [String] = []
        while date <= end {
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            let year = try #require(parts.year)
            let month = try #require(parts.month)
            let day = try #require(parts.day)
            // 系统的星期从周日（1）数起；周一排第 0。
            let expected = (try #require(parts.weekday) + 5) % 7
            if BinanceDates.weekdayIndex(year, month, day) != expected {
                wrongWeekdays.append(BinanceDates.format(year, month, day))
            }
            if day == 1 {
                let length = try #require(calendar.range(of: .day, in: .month, for: date)).count
                if BinanceDates.daysInMonth(year, month) != length { wrongLengths.append("\(year)-\(month)") }
            }
            date = try #require(calendar.date(byAdding: .day, value: 1, to: date))
        }
        #expect(wrongWeekdays.isEmpty, "星期不对的日子：\(wrongWeekdays.prefix(5))")
        #expect(wrongLengths.isEmpty, "天数不对的月份：\(wrongLengths.prefix(5))")
    }

    @Test("周一是 0，周日是 6")
    func mondayFirst() {
        #expect(BinanceDates.weekdayIndex(2026, 11, 23) == 0)
        #expect(BinanceDates.weekdayIndex(2026, 11, 24) == 1)
        #expect(BinanceDates.weekdayIndex(2026, 11, 29) == 6)
    }
}
