import Foundation
import Testing

@testable import ToolBinance

/// 价格、金额与收益率的写法逐条对应 Web 的 `format.test.ts`。
struct BinanceFormatTests {
    @Test(
        "价格：千分位、两位小数",
        arguments: [
            (612.345, "612.35"), (612.0, "612.00"), (1234.5, "1,234.50"), (0.005, "0.01"), (-1234.5, "-1,234.50"),
        ])
    func prices(value: Double, expected: String) {
        #expect(BinanceFormat.price(value) == expected)
    }

    @Test("金额：要求时才带正负号，零永远不带")
    func moneySigns() {
        #expect(BinanceFormat.money(12.3) == "12.30")
        #expect(BinanceFormat.money(12.3, sign: true) == "+12.30")
        #expect(BinanceFormat.money(-12.3, sign: true) == "-12.30")
        #expect(BinanceFormat.money(0, sign: true) == "0.00")
        #expect(BinanceFormat.money(-0.0, sign: true) == "0.00")
        #expect(BinanceFormat.money(-0.004, sign: true) == "0.00", "四舍五入后是 0.00 的数不带任何符号")
        #expect(BinanceFormat.money(1_234_567.891) == "1,234,567.89")
    }

    @Test("持仓的盈亏：正负号写在美元符号前面，零不带号")
    func dollars() {
        #expect(BinanceFormat.dollar(7.04) == "+$7.04")
        #expect(BinanceFormat.dollar(-3.5) == "-$3.50")
        #expect(BinanceFormat.dollar(1234.5) == "+$1,234.50")
        #expect(BinanceFormat.dollar(0) == "$0.00")
        #expect(BinanceFormat.dollar(-0.0) == "$0.00")
        #expect(BinanceFormat.dollar(0.004) == "$0.00", "四舍五入后是 0.00 的，既不是盈利也不是亏损")
        #expect(BinanceFormat.dollar(-0.004) == "$0.00")
    }

    @Test("收益率：两位小数的百分数，不是有限数字时写破折号")
    func percents() {
        #expect(BinanceFormat.percent(0.0123) == "1.23%")
        #expect(BinanceFormat.percent(0.0123, sign: true) == "+1.23%")
        #expect(BinanceFormat.percent(-0.05, sign: true) == "-5.00%")
        #expect(BinanceFormat.percent(0, sign: true) == "0.00%")
        #expect(BinanceFormat.percent(.nan) == "—")
        #expect(BinanceFormat.percent(.infinity) == "—")
        #expect(BinanceFormat.percent(0.00004, sign: true) == "0.00%", "四舍五入后是零的不带号")
        #expect(BinanceFormat.percent(-0.00004, sign: true) == "0.00%")
    }

    @Test(
        "数量：千分位，去掉多余的小数，最多四位",
        arguments: [(3.0, "3"), (0.5, "0.5"), (1234.0, "1,234"), (0.12345, "0.1235"), (0.1, "0.1")])
    func quantities(value: Double, expected: String) {
        #expect(BinanceFormat.qty(value) == expected)
    }

    @Test("盈利红、亏损绿，零与显示成 0.00 的数不上色：红字配一个「0.00」会让人以为赚了")
    func tones() {
        #expect(BinanceFormat.tone(1) == .rise)
        #expect(BinanceFormat.tone(-1) == .fall)
        #expect(BinanceFormat.tone(0) == .neutral)
        #expect(BinanceFormat.tone(-0.0) == .neutral)
        #expect(BinanceFormat.tone(0.004) == .neutral)
        #expect(BinanceFormat.tone(-0.004) == .neutral)
        #expect(BinanceFormat.tone(0.005) == .rise, "刚好够进一位的就是 0.01")
    }

    @Test("方向的两种叫法：动作里叫做多、做空，方向本身叫多头、空头")
    func sideNames() {
        #expect(BinanceFormat.sideLabel(.long) == "做多")
        #expect(BinanceFormat.sideLabel(.short) == "做空")
        #expect(BinanceFormat.sideName(.long) == "多头")
        #expect(BinanceFormat.sideName(.short) == "空头")
    }
}
