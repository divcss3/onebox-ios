import Foundation
import Testing

@testable import ToolBinance

/// 日历格里数字的写法逐条对应 Web `format.test.ts` 里的「the calendar cells」：同一个数，两个客户端写出同一串字。
struct BinanceCalendarFormatTests {
    @Test("格子里一位小数：两位小数放不下一周七分之一宽的格子")
    func oneDecimal() {
        #expect(BinanceFormat.calendarPnl(12.34) == "12.3")
        #expect(BinanceFormat.calendarPnl(1234.5) == "1,234.5")
    }

    @Test("不带正负号：颜色已经说了是盈是亏")
    func noSign() {
        #expect(BinanceFormat.calendarPnl(-4.56) == "4.6")
        #expect(BinanceFormat.calendarPnl(4.56) == "4.6")
        #expect(BinanceFormat.abbreviatedCalendarPnl(-12_345) == "12.3k")
        #expect(BinanceFormat.abbreviatedCalendarPnl(12_345) == "12.3k")
    }

    @Test("舍入按人看到的十进制数，不按它的二进制近似值：12.35 是 12.4，不是 12.3")
    func roundsWhatAPersonSees() {
        #expect(BinanceFormat.calendarPnl(12.35) == "12.4")
    }

    @Test("四舍五入后是零的一天写成普通的 0.0，正负零一样")
    func roundsToNothing() {
        for value in [0, -0.0, 0.04, -0.04] {
            #expect(BinanceFormat.calendarPnl(value) == "0.0")
        }
    }

    @Test("按显示出来的数字上色：盈利红、亏损绿，读作 0.0 的哪个都不是")
    func tones() {
        #expect(BinanceFormat.calendarTone(3) == .rise)
        #expect(BinanceFormat.calendarTone(-3) == .fall)
        #expect(BinanceFormat.calendarTone(0) == .neutral)
        #expect(BinanceFormat.calendarTone(0.04) == .neutral)
        #expect(BinanceFormat.calendarTone(-0.04) == .neutral)
        #expect(BinanceFormat.calendarTone(0.05) == .rise, "刚好够进一位的就是 0.1")
    }

    /// 去掉正负号之后只剩颜色在说盈亏，读屏软件看不见颜色：它们读到的是这个词。
    @Test("用文字说这一天是盈是亏，给看不见颜色的人；读作 0.0 的不说")
    func senseInWords() {
        #expect(BinanceFormat.calendarSense(3) == "盈利")
        #expect(BinanceFormat.calendarSense(-3) == "亏损")
        #expect(BinanceFormat.calendarSense(0) == "")
        #expect(BinanceFormat.calendarSense(0.04) == "")
        #expect(BinanceFormat.calendarSense(-0.04) == "")
    }

    @Test(
        "一千以上缩写成 k，免得撑破格子：四舍五入之后才到一千的也要缩",
        arguments: [
            (999.9, "999.9"), (1000, "1k"), (1234, "1.2k"), (999.96, "1k"), (12.34, "12.3"), (0, "0.0"),
            (-1234, "1.2k"), (1_500_000, "1500k"),
        ])
    func abbreviates(value: Double, expected: String) {
        #expect(BinanceFormat.abbreviatedCalendarPnl(value) == expected)
    }

    @Test("缩写按先舍入再换算：999.95 与 1049.9 的分界")
    func abbreviationBoundaries() {
        // 999.95 乘 10 是 9999.5：四舍五入到 10000，即 1000.0，缩成 1k。
        #expect(BinanceFormat.abbreviatedCalendarPnl(999.95) == "1k")
        #expect(BinanceFormat.abbreviatedCalendarPnl(999.94) == "999.9")
        // 1250 / 1000 = 1.25，toFixed(1) 取较大的那个（1.3），与 JavaScript 一致。
        #expect(BinanceFormat.abbreviatedCalendarPnl(1250) == "1.3k")
        #expect(BinanceFormat.abbreviatedCalendarPnl(1049) == "1k")
        #expect(BinanceFormat.abbreviatedCalendarPnl(1050) == "1.1k")
    }

    @Test("不是有限数字写破折号，不写 NaN 或 ∞")
    func nonFiniteIsADash() {
        #expect(BinanceFormat.abbreviatedCalendarPnl(.nan) == "—")
        #expect(BinanceFormat.abbreviatedCalendarPnl(.infinity) == "—")
        #expect(BinanceFormat.calendarPnl(.nan) == "—")
    }
}
