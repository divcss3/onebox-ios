import Testing

@testable import ToolFund

struct FundDatesTests {
    @Test("严格写法拆成年月日；多一位、少一位、分隔符不对、全角数字都不认")
    func strictParts() throws {
        let parts = try #require(FundDates.strictParts("2026-12-08"))
        #expect(parts.year == 2026 && parts.month == 12 && parts.day == 8)
        for bad in ["2026-1-08", "2026-12-8", "26-12-08", "2026/12/08", "2026-12-088", "２０２６-12-08", "", "abcd-ef-gh"] {
            #expect(FundDates.strictParts(bad) == nil, "\(bad)")
        }
    }

    @Test("紧挨着 `0` 与 `9` 的字符不是数字：区间两端写错一位就会放进来")
    func neighbouringCharactersAreNotDigits() {
        for bad in ["2026-0:-01", "2026-01-0:", "202:-01-01", "2026-0/-01", "2026-01-0/", "202/-01-01"] {
            #expect(FundDates.strictParts(bad) == nil, "\(bad)")
        }
    }

    @Test("每月的天数，二月看闰年")
    func daysInMonth() {
        #expect([1, 3, 5, 7, 8, 10, 12].allSatisfy { FundDates.daysInMonth(2026, $0) == 31 })
        #expect([4, 6, 9, 11].allSatisfy { FundDates.daysInMonth(2026, $0) == 30 })
        #expect(FundDates.daysInMonth(2026, 2) == 28)
        #expect(FundDates.daysInMonth(2024, 2) == 29)
        #expect(FundDates.daysInMonth(1900, 2) == 28)
        #expect(FundDates.daysInMonth(2000, 2) == 29)
    }

    // MARK: 日历上的加减（向量取自 Web 的 `dates.test.ts`，再补跨年、闰日与 1970 年前后的边界）

    @Test("写成 YYYY-MM-DD：月与日补成两位")
    func format() {
        #expect(FundDates.format(2026, 1, 2) == "2026-01-02")
        #expect(FundDates.format(2026, 12, 31) == "2026-12-31")
        #expect(FundDates.format(2026, 10, 9) == "2026-10-09")
    }

    @Test("按日历顺序比较：位数相同的数字串，字典序就是日历顺序")
    func isBefore() {
        #expect(FundDates.isBefore("2026-01-01", "2026-01-02"))
        #expect(!FundDates.isBefore("2026-01-02", "2026-01-02"))
        #expect(!FundDates.isBefore("2026-02-01", "2026-01-31"))
        #expect(FundDates.isBefore("2025-12-31", "2026-01-01"))
    }

    @Test("星期几：0 是周日，6 是周六")
    func weekday() {
        #expect(FundDates.weekday("2026-01-01") == 4)  // 周四，Web 测试里的向量
        #expect(FundDates.weekday("1970-01-01") == 4)
        #expect(FundDates.weekday("1969-12-31") == 3)
        #expect(FundDates.weekday("2026-12-06") == 0)
        #expect(FundDates.weekday("2026-12-07") == 1)
        #expect(FundDates.weekday("2026-12-12") == 6)
        #expect(FundDates.weekday("2000-02-29") == 2)
        #expect(FundDates.weekday("2024-02-29") == 4)
        #expect(FundDates.weekday("2026-1-01") == nil)
    }

    @Test("加减天数：跨月、跨年、闰日，不受时区影响")
    func addingDays() {
        #expect(FundDates.addingDays("2026-01-31", 1) == "2026-02-01")
        #expect(FundDates.addingDays("2026-03-01", -1) == "2026-02-28")
        #expect(FundDates.addingDays("2024-03-01", -1) == "2024-02-29")
        #expect(FundDates.addingDays("2026-12-31", 1) == "2027-01-01")
        #expect(FundDates.addingDays("2026-01-01", -1) == "2025-12-31")
        #expect(FundDates.addingDays("2026-06-15", -30) == "2026-05-16")
        #expect(FundDates.addingDays("2026-01-05", -30) == "2025-12-06")
        #expect(FundDates.addingDays("2026-06-15", -365) == "2025-06-15")
        #expect(FundDates.addingDays("2026-06-15", 0) == "2026-06-15")
        #expect(FundDates.addingDays("1970-01-01", -1) == "1969-12-31")
        #expect(FundDates.addingDays("2000-02-28", 1) == "2000-02-29")
        #expect(FundDates.addingDays("1900-02-28", 1) == "1900-03-01")
        #expect(FundDates.addingDays("2026-06-15x", 1) == nil)
    }

    @Test("加减天数与星期几互相印证：每加一天星期往后一格，走满四百年还回到原处")
    func addingDaysWalksTheWeek() throws {
        var date = "2026-01-01"
        var expected = try #require(FundDates.weekday(date))
        for _ in 0..<800 {
            date = try #require(FundDates.addingDays(date, 1))
            expected = (expected + 1) % 7
            #expect(FundDates.weekday(date) == expected, "\(date)")
        }
        let back = try #require(FundDates.addingDays(date, -800))
        #expect(back == "2026-01-01")
        #expect(FundDates.addingDays("2026-03-01", 146_097) == "2426-03-01")
    }

    @Test("年初：当年的一月一日")
    func yearStart() {
        #expect(FundDates.yearStart("2026-11-20") == "2026-01-01")
        #expect(FundDates.yearStart("2026-01-01") == "2026-01-01")
        #expect(FundDates.yearStart("nonsense") == nil)
    }
}
