import Foundation
import Testing

@testable import ToolFund

/// 逐条对应 Web 的 `format.test.ts`：两个客户端对同一个数该写出同一串字。
struct FundFormatTests {
    @Test(
        "金额是千分位、两位小数",
        arguments: [
            (1234.5, "1,234.50"), (0.0, "0.00"), (20004.23, "20,004.23"), (1_234_567.89, "1,234,567.89"),
            (-1_234_567.89, "-1,234,567.89"), (12, "12.00"), (999.999, "1,000.00"),
        ])
    func money(value: Double, expected: String) {
        #expect(FundFormat.money(value) == expected)
    }

    @Test(
        "金额按人看到的十进制数四舍五入，不受二进制误差影响：1.005 写成 1.01，而不是 toFixed 的 1.00",
        arguments: [
            (1.005, "1.01"), (2.675, "2.68"), (0.125, "0.13"), (12.345, "12.35"), (99999.995, "100,000.00"),
            (0.005, "0.01"), (0.0049999, "0.00"), (123_456_789.125, "123,456,789.13"), (1e-7, "0.00"),
            (1e16, "10,000,000,000,000,000.00"),
        ])
    func moneyRoundsWhatTheReaderSees(value: Double, expected: String) {
        #expect(FundFormat.money(value) == expected)
    }

    @Test("带号的金额：正数加「+」，负数加「-」，零不带号")
    func signedMoney() {
        #expect(FundFormat.money(12.3, sign: true) == "+12.30")
        #expect(FundFormat.money(-5, sign: true) == "-5.00")
        #expect(FundFormat.money(0, sign: true) == "0.00")
        #expect(FundFormat.money(1234.5, sign: true) == "+1,234.50")
        #expect(FundFormat.money(-1_234_567.89, sign: true) == "-1,234,567.89")
    }

    @Test("负零当作零，没有负号，也不上色")
    func negativeZero() {
        #expect(FundFormat.money(-0.0) == "0.00")
        #expect(FundFormat.money(-0.0, sign: true) == "0.00")
        #expect(FundFormat.tone(-0.0) == .neutral)
    }

    @Test("比 0 略小、舍入后是 0.00 的负数仍带负号，与 Intl 一样")
    func tinyNegatives() {
        #expect(FundFormat.money(-0.004) == "-0.00")
        #expect(FundFormat.money(-0.004, sign: true) == "-0.00")
    }

    @Test("不是有限的数写破折号，不写 NaN")
    func notFinite() {
        #expect(FundFormat.money(.nan) == "—")
        #expect(FundFormat.money(.infinity) == "—")
        #expect(FundFormat.shares(.nan) == "—")
    }

    @Test(
        "份额最多四位小数，整数不带小数点，有千分位",
        arguments: [
            (6400.1234, "6,400.1234"), (3000.5, "3,000.5"), (1500.0, "1,500"), (0.0, "0"), (0.12345, "0.1235"),
            (1.00005, "1.0001"), (-12.5, "-12.5"), (1_234_567.0, "1,234,567"),
        ])
    func shares(value: Double, expected: String) {
        #expect(FundFormat.shares(value) == expected)
    }

    @Test("涨跌语气：正数涨、负数跌、零中性")
    func tone() {
        #expect(FundFormat.tone(1) == .rise)
        #expect(FundFormat.tone(-1) == .fall)
        #expect(FundFormat.tone(0) == .neutral)
        #expect(FundFormat.tone(0.001) == .rise)
    }

    @Test(
        "日涨跌幅：正数带「+」，两位小数，后面是百分号",
        arguments: [(1.23, "+1.23%"), (-0.5, "-0.50%"), (0.0, "0.00%"), (10.0, "+10.00%"), (0.005, "+0.01%")])
    func change(pct: Double, expected: String) {
        #expect(FundFormat.change(pct) == expected)
    }

    @Test(
        "定投金额按 JavaScript 的 String(number) 写：整数不带小数点",
        arguments: [
            (100.0, "100"), (12.5, "12.5"), (0.1, "0.1"), (50.0, "50"), (123_456_789_012_345.0, "123456789012345"),
        ])
    func plain(value: Double, expected: String) {
        #expect(FundFormat.plain(value) == expected)
    }

    // MARK: 盈亏日历与曲线坐标轴（向量取自 Web 的 `format.test.ts` 与 `chart.test.ts`）

    @Test(
        "日历里的金额：一位小数，千分位，带正负号",
        arguments: [(12.34, "+12.3"), (-5.0, "-5.0"), (1234.56, "+1,234.6"), (-1234.56, "-1,234.6")])
    func calendarPl(value: Double, expected: String) {
        #expect(FundFormat.calendarPl(value) == expected)
    }

    @Test(
        "按人看到的十进制数四舍五入：12.35 写成 +12.4，不是二进制误差下的 12.3",
        arguments: [(12.35, "+12.4"), (-12.35, "-12.4"), (0.05, "+0.1"), (2.25, "+2.3")])
    func calendarPlRoundsWhatYouSee(value: Double, expected: String) {
        #expect(FundFormat.calendarPl(value) == expected)
    }

    @Test(
        "读作 0.0 的不带号：零、负零、不到半个单位的小数",
        arguments: [0.0, -0.0, 0.04, -0.04, 0.049999])
    func calendarPlZero(value: Double) {
        #expect(FundFormat.calendarPl(value) == "0.0")
        #expect(FundFormat.calendarTone(value) == .neutral)
    }

    @Test("涨跌色按显示出来的数字定：读作 0.0 的不上红绿")
    func calendarTone() {
        #expect(FundFormat.calendarTone(0.06) == .rise)
        #expect(FundFormat.calendarTone(-0.06) == .fall)
        #expect(FundFormat.calendarTone(1234.5) == .rise)
        #expect(FundFormat.calendarTone(.nan) == .neutral)
    }

    @Test(
        "一万以上用「万」缩写，免得撑破格子",
        arguments: [
            (12_345.67, "+1.2万"), (-20_000.0, "-2万"), (10_000.0, "+1万"), (99_999.0, "+10万"), (-15_500.0, "-1.6万"),
        ])
    func abbreviated(value: Double, expected: String) {
        #expect(FundFormat.abbreviatedCalendarPl(value) == expected)
    }

    @Test(
        "不到一万照旧写一位小数",
        arguments: [(1234.56, "+1,234.6"), (-0.5, "-0.5"), (0.0, "0.0"), (9999.94, "+9,999.9")])
    func abbreviatedBelowTenThousand(value: Double, expected: String) {
        #expect(FundFormat.abbreviatedCalendarPl(value) == expected)
    }

    @Test("读不到的数写破折号")
    func unreadableFigures() {
        #expect(FundFormat.calendarPl(.nan) == "—")
        #expect(FundFormat.calendarPl(.infinity) == "—")
        #expect(FundFormat.abbreviatedCalendarPl(.nan) == "—")
        #expect(FundFormat.axisTick(.nan) == "—")
    }

    @Test(
        "纵轴刻度：千分位，整数不带小数，正数不加加号",
        arguments: [(1234.0, "1,234"), (1_000_000.0, "1,000,000"), (-500.0, "-500"), (0.0, "0")])
    func axisTickWholeNumbers(value: Double, expected: String) {
        #expect(FundFormat.axisTick(value) == expected)
    }

    @Test(
        "纵轴刻度只写它自己需要的小数位，至多六位",
        arguments: [
            (9.5, "9.5"), (9.0, "9"), (0.25, "0.25"), (0.05, "0.05"), (0.125, "0.125"), (0.000125, "0.000125"),
            (0.1234567, "0.123457"),
        ])
    func axisTickDecimals(value: Double, expected: String) {
        #expect(FundFormat.axisTick(value) == expected)
    }

    @Test("纵轴刻度没有负零：-0 与小到可以忽略的负数都写 0")
    func axisTickNeverNegativeZero() {
        #expect(FundFormat.axisTick(-0.0) == "0")
        #expect(FundFormat.axisTick(-1e-12) == "0")
        #expect(FundFormat.axisTick(1e-12) == "0")
    }
}
