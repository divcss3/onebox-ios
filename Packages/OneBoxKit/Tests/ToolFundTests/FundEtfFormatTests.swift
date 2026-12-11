import Foundation
import Testing

@testable import ToolFund

/// 向量抄自 Web 的 `etfFormat.test.ts`：两个客户端对同一个数该写出同一串字。
struct FundEtfFormatTests {
    @Test("带正负号、两位小数；百分点不带 %")
    func signedFigures() {
        #expect(FundEtfFormat.pct(9.384) == "+9.38%")
        #expect(FundEtfFormat.pct(-0.5) == "-0.50%")
        #expect(FundEtfFormat.point(-0.83) == "-0.83")
        #expect(FundEtfFormat.point(1.2) == "+1.20")
    }

    @Test("零与四舍五入成零的不带号")
    func zeroHasNoSign() {
        #expect(FundEtfFormat.pct(0) == "0.00%")
        #expect(FundEtfFormat.pct(-0.0) == "0.00%")
        #expect(FundEtfFormat.pct(-0.004) == "0.00%")
        #expect(FundEtfFormat.point(0.004) == "0.00")
        #expect(FundEtfFormat.point(-0.004) == "0.00")
    }

    @Test("没有数用破折号：缺的、不是数的、无穷大的都一样")
    func missingFigures() {
        #expect(FundEtfFormat.pct(nil) == "—")
        #expect(FundEtfFormat.point(.nan) == "—")
        #expect(FundEtfFormat.fee(nil) == "—")
        #expect(FundEtfFormat.fee(.infinity) == "—")
        #expect(FundEtfFormat.nav(.infinity) == "—")
        #expect(FundEtfFormat.nav(nil) == "—")
        #expect(FundEtfFormat.pct(-.infinity) == "—")
    }

    @Test("费率不带号，净值四位小数")
    func feeAndNav() {
        #expect(FundEtfFormat.fee(0.65) == "0.65%")
        #expect(FundEtfFormat.fee(0) == "0.00%")
        #expect(FundEtfFormat.nav(1.9384) == "1.9384")
        #expect(FundEtfFormat.nav(2) == "2.0000")
        #expect(FundEtfFormat.nav(-1.5) == "-1.5000", "净值不会是负的，但写法仍与 Web 的 Intl 一致：负号照写")
    }

    @Test("舍入按人看到的十进制，与 Web 的 Intl 一致：1.005 写成 1.01，而不是二进制误差下的 1.00")
    func roundsTheWayTheWebDoes() {
        #expect(FundEtfFormat.pct(1.005) == "+1.01%")
        #expect(FundEtfFormat.pct(-1.005) == "-1.01%")
        #expect(FundEtfFormat.point(0.005) == "+0.01")
        #expect(FundEtfFormat.fee(0.285) == "0.29%")
        #expect(FundEtfFormat.nav(1.00005) == "1.0001")
        #expect(FundEtfFormat.nav(1.99995) == "2.0000")
    }

    @Test("大数带千分位；极小的数写成零而不是科学计数法")
    func groupingAndTinyValues() {
        #expect(FundEtfFormat.pct(1234.5) == "+1,234.50%")
        #expect(FundEtfFormat.point(-12345.678) == "-12,345.68")
        #expect(FundEtfFormat.pct(0.0000001) == "0.00%")
        #expect(FundEtfFormat.nav(1234.5678) == "1,234.5678")
    }

    @Test("颜色：正涨负跌，零用正文色，没有数用次要色；看的是原值，不是写出来的字")
    func tones() {
        #expect(FundEtfFormat.tone(5) == .rise)
        #expect(FundEtfFormat.tone(-5) == .fall)
        #expect(FundEtfFormat.tone(0) == .ink)
        #expect(FundEtfFormat.tone(-0.0) == .ink)
        #expect(FundEtfFormat.tone(nil) == .soft)
        #expect(FundEtfFormat.tone(.nan) == .soft)
        #expect(FundEtfFormat.tone(-0.004) == .fall, "写出来是「0.00%」，仍按负数上色，与 Web 一致")
    }

    @Test("简称去掉「纳斯达克100ETF」，其他名字原样")
    func shortNames() {
        #expect(FundEtfFormat.shortName("嘉实纳斯达克100ETF") == "嘉实")
        #expect(FundEtfFormat.shortName("华泰柏瑞纳斯达克100ETF") == "华泰柏瑞")
        #expect(FundEtfFormat.shortName("某某ETF") == "某某ETF")
        #expect(FundEtfFormat.shortName("纳斯达克100ETF基金") == "纳斯达克100ETF基金", "只去结尾的那一串")
        #expect(FundEtfFormat.shortName("") == "")
    }

    @Test("短日期只留月日，格式不符原样返回")
    func shortDates() {
        #expect(FundEtfFormat.shortDate("2026-10-22") == "10-22")
        #expect(FundEtfFormat.shortDate("") == "")
        #expect(FundEtfFormat.shortDate("10/22") == "10/22")
        #expect(FundEtfFormat.shortDate("2026-10-2") == "2026-10-2")
        #expect(FundEtfFormat.shortDate("2026/10/22") == "2026/10/22")
        #expect(FundEtfFormat.shortDate("2026/10-22") == "2026/10-22", "只有第一个分隔符不对")
        #expect(FundEtfFormat.shortDate("2026-10/22") == "2026-10/22", "只有第二个分隔符不对")
        #expect(FundEtfFormat.shortDate("2026-1a-22") == "2026-1a-22", "月日里夹了不是数字的字符")
        #expect(FundEtfFormat.shortDate("2026-10-22 ") == "2026-10-22 ", "多一个空格就不是这个格式")
        #expect(FundEtfFormat.shortDate("２０２６-10-22") == "２０２６-10-22", "全角数字不是数字")
    }

    @Test("只有与整体不一致的净值日才单独标出")
    func oddDates() {
        #expect(FundEtfFormat.oddDate("2026-10-22", expected: "2026-10-22") == nil)
        #expect(FundEtfFormat.oddDate("", expected: "2026-10-22") == nil)
        #expect(FundEtfFormat.oddDate("2026-10-21", expected: "2026-10-22") == "10-21")
        #expect(FundEtfFormat.oddDate("2026-10-21", expected: "") == "10-21", "整体没有日期时，这只基金的日期照样标出")
    }

    @Test("并列时都在，没有人拿到时是空数组")
    func winners() {
        let items = [
            etfItem(code: "A", awards: [.lowestFee]),
            etfItem(code: "B", awards: [.bestReal, .lowestFee]),
            etfItem(code: "C"),
        ]
        #expect(FundEtfFormat.winners(items, award: .lowestFee).map(\.code) == ["A", "B"])
        #expect(FundEtfFormat.winners(items, award: .bestReal).map(\.code) == ["B"])
        #expect(FundEtfFormat.winners(items, award: .lowestPremium).isEmpty)
    }

    @Test("奖项的名字与顺序：含金量、溢价、费率")
    func awardLabels() {
        #expect(EtfAward.allCases.map(\.label) == ["含金量最高", "溢价最低", "费率最低"])
    }
}
