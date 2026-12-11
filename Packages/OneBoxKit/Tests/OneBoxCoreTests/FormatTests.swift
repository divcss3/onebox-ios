import Foundation
import Testing

@testable import OneBoxCore

/// kib 是 1024 的幂：`kib(2)` 是 1 MB。`pow` 在参数数组的字面量里重载有歧义，所以单独写一个。
private func kib(_ power: Int) -> Double {
    Double(1 << (10 * power))
}

@Suite("Format.duration")
struct FormatDurationTests {
    @Test(
        "取最大的非零单位，紧随其后的单位也非零时一并带上",
        arguments: [
            (0.0, "0 秒"),
            (1, "1 秒"),
            (59, "59 秒"),
            (60, "1 分钟"),
            (61, "1 分钟 1 秒"),
            (3599, "59 分钟 59 秒"),
            (3600, "1 小时"),
            (3660, "1 小时 1 分钟"),
            (3661, "1 小时 1 分钟"),
            (86_399, "23 小时 59 分钟"),
            (86_400, "1 天"),
            (90_000, "1 天 1 小时"),
            (90_061, "1 天 1 小时"),
            (Double(3 * 86_400 + 4 * 3600 + 5 * 60), "3 天 4 小时"),
            (Double(8 * 86_400 + 59 * 60), "8 天"),
        ])
    func writesSeconds(seconds: Double, expected: String) {
        #expect(Format.duration(seconds) == expected)
    }

    @Test("小数部分舍掉，负数、NaN 与无穷都写成 0 秒")
    func dropsFractionsAndNeverGoesBelowZero() {
        #expect(Format.duration(59.9) == "59 秒")
        #expect(Format.duration(-5) == "0 秒")
        #expect(Format.duration(.nan) == "0 秒")
        #expect(Format.duration(.infinity) == "0 秒")
        #expect(Format.duration(-.infinity) == "0 秒")
    }
}

@Suite("Format.bytes")
struct FormatBytesTests {
    @Test(
        "二进制单位，保留一位小数，为零时省略小数",
        arguments: [
            (0.0, "0 B"),
            (1, "1 B"),
            (1023, "1023 B"),
            (1024, "1 KB"),
            (1536, "1.5 KB"),
            (Double(1024 * 1024 - 1), "1024 KB"),
            (Double(1024 * 1024), "1 MB"),
            (1_310_720, "1.3 MB"),
            (Double(5 * 1024 * 1024 * 1024), "5120 MB"),
        ])
    func writesBytes(bytes: Double, expected: String) {
        #expect(Format.bytes(bytes) == expected)
    }

    @Test("负数与 NaN 当作没有字节")
    func treatsNonsenseAsNothing() {
        #expect(Format.bytes(-1) == "0 B")
        #expect(Format.bytes(.nan) == "0 B")
    }
}

@Suite("Format.size")
struct FormatSizeTests {
    @Test(
        "二进制单位，一位小数，一直写到 PB",
        arguments: [
            (0.0, "0 B"),
            (1, "1 B"),
            (512, "512 B"),
            (1023, "1023 B"),
            (1024, "1.0 KB"),
            (1536, "1.5 KB"),
            (kib(2), "1.0 MB"),
            (5.5 * kib(2), "5.5 MB"),
            (8 * kib(3), "8.0 GB"),
            (118.4 * kib(3), "118.4 GB"),
            (2 * kib(4), "2.0 TB"),
            (3 * kib(5), "3.0 PB"),
        ])
    func writesSizes(bytes: Double, expected: String) {
        #expect(Format.size(bytes) == expected)
    }

    @Test("字节数四舍五入取整，因为速率不一定是整数")
    func roundsTheByteCount() {
        #expect(Format.size(12.5) == "13 B")
        #expect(Format.size(0.4) == "0 B")
    }

    @Test("一位小数正好是一半时往上进（与网页一致）：系统的 %.1f 会把 1.25 写成 1.2，这里要 1.3")
    func roundsHalvesUpLikeTheWeb() {
        #expect(Format.size(1280) == "1.3 KB")  // 1.25 KB
        #expect(Format.size(2304) == "2.3 KB")  // 2.25 KB
        #expect(Format.size(3328) == "3.3 KB")  // 3.25 KB
        #expect(Format.size(1792) == "1.8 KB")  // 1.75 KB，两种口径都进位
        #expect(Format.bytes(1280) == "1.3 KB")
    }

    @Test("oneDecimal 与 toFixed(1) 一致：正好一半时按绝对值进位，负数对称，比 0 略小的负数仍带负号")
    func oneDecimalMatchesToFixed() {
        #expect(Format.oneDecimal(5) == "5.0")
        #expect(Format.oneDecimal(5.44) == "5.4")
        #expect(Format.oneDecimal(47.25) == "47.3")
        #expect(Format.oneDecimal(0.25) == "0.3")
        #expect(Format.oneDecimal(-0.25) == "-0.3")
        #expect(Format.oneDecimal(-12.34) == "-12.3")
        #expect(Format.oneDecimal(-0.04) == "-0.0")
        #expect(Format.oneDecimal(1e300).hasPrefix("1000000000000000052"))
    }

    @Test("差一点够 1024 就进位，不写 1024.0")
    func movesUpAUnitInsteadOfPrinting1024() {
        #expect(Format.size(kib(2) - 1) == "1.0 MB")
        #expect(Format.size(kib(3) - 1) == "1.0 GB")
    }

    @Test("超出最大单位的数仍用最大单位写")
    func keepsTheLargestUnitBeyondIt() {
        #expect(Format.size(2048 * kib(5)) == "2048.0 PB")
    }

    @Test("负数、NaN 与无穷没有数字，写破折号", arguments: [-1.0, .nan, .infinity])
    func hasNoFigure(bytes: Double) {
        #expect(Format.size(bytes) == "—")
        #expect(Format.noFigure == "—")
    }
}

@Suite("Format.dateTime 与 Format.clock")
struct FormatDateTimeTests {
    private let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    private let newYork = TimeZone(identifier: "America/New_York")!

    @Test("按读者所在的时区写出时刻，精确到分钟")
    func writesTheInstantInTheReadersZone() {
        let iso = "2026-11-06T01:05:59Z"

        #expect(Format.dateTime(iso, timeZone: shanghai) == "2026-11-06 09:05")
        #expect(Format.dateTime(iso, timeZone: newYork) == "2026-11-05 20:05")
    }

    @Test("不指定时区时用设备当前的时区")
    func defaultsToTheDevicesZone() {
        let date = Date(timeIntervalSince1970: 1_793_927_159)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let expected = String(
            format: "%04d-%02d-%02d %02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!)

        #expect(Format.dateTime(date.formatted(.iso8601)) == expected)
    }

    @Test("每一段都补成两位，深夜与零点照实写")
    func padsEveryPart() {
        #expect(Format.dateTime("2027-01-02T23:59:00+08:00", timeZone: shanghai) == "2027-01-02 23:59")
        #expect(Format.dateTime("2027-01-02T00:00:00+08:00", timeZone: shanghai) == "2027-01-02 00:00")
    }

    @Test("带毫秒的时间也能读")
    func readsFractionalSeconds() {
        #expect(Format.dateTime("2026-11-06T01:05:59.123Z", timeZone: shanghai) == "2026-11-06 09:05")
    }

    @Test("读不懂的原样交回，不写 NaN")
    func handsBackWhatItCannotRead() {
        #expect(Format.dateTime("last tuesday", timeZone: shanghai) == "last tuesday")
        #expect(Format.dateTime("", timeZone: shanghai) == "")
    }

    @Test("clock 写出一天里的时刻，精确到秒")
    func clockWritesTheTimeOfDay() {
        let morning = Date(timeIntervalSince1970: 1_793_927_159)  // 2026-11-06 01:05:59 UTC

        #expect(Format.clock(morning, timeZone: shanghai) == "09:05:59")
        #expect(Format.clock(Date(timeIntervalSince1970: 1_793_980_799), timeZone: shanghai) == "23:59:59")
    }
}

@Suite("Format.toFixed")
struct FormatToFixedTests {
    @Test(
        "恰好落在正中间的数取较大的那个，和 JavaScript 的 toFixed 一样，不像系统的 %.2f 取偶数",
        arguments: [
            (0.125, 2, "0.13"), (0.375, 2, "0.38"), (2.5, 0, "3"), (0.5, 0, "1"), (1.5, 0, "2"),
            (0.0625, 3, "0.063"), (10.25, 1, "10.3"), (0.25, 1, "0.3"), (0.05, 1, "0.1"),
        ])
    func roundsTiesUp(value: Double, digits: Int, expected: String) {
        #expect(Format.toFixed(value, digits) == expected)
    }

    @Test(
        "不在正中间的数照常四舍五入",
        arguments: [
            (47.34, 1, "47.3"), (33.04, 1, "33.0"), (100, 1, "100.0"), (0, 1, "0.0"), (2.294, 2, "2.29"),
            (8.345, 2, "8.35"), (0.7, 0, "1"), (123_456.789, 2, "123456.79"), (5, 3, "5.000"),
            (1234.5678, 3, "1234.568"), (0.000001, 2, "0.00"),
        ])
    func roundsTheRest(value: Double, digits: Int, expected: String) {
        #expect(Format.toFixed(value, digits) == expected)
    }

    @Test(
        "对二进制表示略偏小、乘上 10 的幂后却恰好凑成 x.5 的数往下取，和 JavaScript 的 toFixed 一样，不当成正中间",
        arguments: [
            (1.45, 1, "1.4"), (0.15, 1, "0.1"), (0.35, 1, "0.3"), (4.35, 1, "4.3"), (2.675, 2, "2.67"),
            (1.255, 2, "1.25"), (0.285, 2, "0.28"), (1.005, 2, "1.00"),
        ])
    func doesNotMistakeProductsForTies(value: Double, digits: Int, expected: String) {
        #expect(Format.toFixed(value, digits) == expected)
    }

    @Test("负数先写负号再取绝对值，和 JavaScript 的 toFixed 一样；负零没有负号")
    func negatives() {
        #expect(Format.toFixed(-2.5, 0) == "-3")
        #expect(Format.toFixed(-0.04, 1) == "-0.0")
        #expect(Format.toFixed(-1.25, 1) == "-1.3")
        #expect(Format.toFixed(-0.0, 1) == "0.0")
    }

    @Test("不是有限的数写成 JavaScript 的写法")
    func nonFinite() {
        #expect(Format.toFixed(.nan, 1) == "NaN")
        #expect(Format.toFixed(.infinity, 1) == "Infinity")
        #expect(Format.toFixed(-.infinity, 1) == "-Infinity")
    }

    @Test("大到没有小数位的数不会溢出")
    func hugeValues() {
        #expect(Format.toFixed(1e20, 1) == "100000000000000000000.0")
        #expect(Format.toFixed(4.5e15, 0) == "4500000000000000")
    }
}

@Suite("Format.grouped")
struct FormatGroupedTests {
    @Test(
        "千分位：整数部分每三位一个逗号，小数补到最少位数、多余的零去掉",
        arguments: [
            (0.0, 2, 2, "0.00"), (12, 2, 2, "12.00"), (1234.5, 2, 2, "1,234.50"), (1_234_567.891, 2, 2, "1,234,567.89"),
            (1000, 0, 4, "1,000"), (0.5, 0, 4, "0.5"), (1.50000, 0, 4, "1.5"), (2, 4, 4, "2.0000"),
            (999_999.999, 2, 2, "1,000,000.00"),
        ])
    func groupsAndPadsDecimals(value: Double, minFraction: Int, maxFraction: Int, expected: String) {
        #expect(Format.grouped(value, minFraction: minFraction, maxFraction: maxFraction) == expected)
    }

    @Test(
        "舍入按人看到的十进制数，与 Web 的 Intl 一致：1.005 写成 1.01，而不是二进制误差下的 1.00",
        arguments: [
            (1.005, 2, "1.01"), (0.285, 2, "0.29"), (2.675, 2, "2.68"), (12.35, 1, "12.4"), (1.00005, 4, "1.0001"),
            (0.0000001, 2, "0.00"),
        ])
    func roundsTheWayIntlDoes(value: Double, digits: Int, expected: String) {
        #expect(Format.grouped(value, minFraction: digits, maxFraction: digits) == expected)
    }

    @Test("只去最少位数之外的末尾零")
    func keepsTheMinimumDigits() {
        #expect(Format.grouped(3.1000, minFraction: 2, maxFraction: 4) == "3.10")
        #expect(Format.grouped(3.1001, minFraction: 2, maxFraction: 4) == "3.1001")
    }

    @Test("不是有限数字的数写破折号：Decimal 装不下它们，不能崩溃")
    func notFiniteNumbers() {
        #expect(Format.grouped(.infinity, minFraction: 2, maxFraction: 2) == Format.noFigure)
        #expect(Format.grouped(.nan, minFraction: 0, maxFraction: 4) == Format.noFigure)
    }
}
