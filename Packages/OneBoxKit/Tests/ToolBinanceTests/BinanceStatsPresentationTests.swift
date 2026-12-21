import Foundation
import Testing

@testable import ToolBinance

/// 「收益」卡上的文字逐条对应 Web 的 `StatsCard.vue`：同一份数据，两个客户端写出同一串字。
struct BinanceStatsPresentationTests {
    @Test("当前资金与起始资金：两位小数、千分位")
    func capital() {
        #expect(BinanceStatsPresentation.capital(makeStats(total: 12.5)) == "当前资金 1,012.50 美元，起始 1,000.00 美元")
    }

    @Test("四块统计：今日、本月、本年、累计，收益率与净盈亏都带正负号")
    func tiles() {
        let tiles = BinanceStatsPresentation.tiles(makeStats(total: 12.5))
        #expect(tiles.map(\.key) == [.today, .month, .year, .total])
        #expect(tiles.map(\.id) == [.today, .month, .year, .total])
        #expect(tiles.map(\.label) == ["今日", "本月", "本年", "累计"])
        #expect(tiles.map(\.ratio) == ["+0.32%", "+1.25%", "+1.25%", "+1.25%"])
        #expect(tiles.map(\.amount) == ["+3.20", "+12.50", "+12.50", "+12.50"])
        #expect(tiles.map(\.tone) == [.rise, .rise, .rise, .rise])
    }

    @Test("亏损写负号、绿色；零与读作 0.00 的不带号、不上色")
    func tileSigns() {
        func period(_ label: String, _ pnl: Double) -> BinancePeriod {
            BinancePeriod(label: label, pnl: pnl, opening: 1000, ratio: pnl / 1000)
        }
        let stats = BinanceStats(
            startCapital: 1000, capital: 990, total: period("total", -10), today: period("2026-11-24", 0),
            month: period("2026-11", -0.004), year: period("2026", 0.004))
        let tiles = BinanceStatsPresentation.tiles(stats)
        #expect(tiles.map(\.amount) == ["0.00", "0.00", "0.00", "-10.00"])
        #expect(tiles.map(\.ratio) == ["0.00%", "0.00%", "0.00%", "-1.00%"])
        #expect(tiles.map(\.tone) == [.neutral, .neutral, .neutral, .fall])
        #expect(tiles.map(\.key) == [.today, .month, .year, .total])
    }

    @Test("读屏软件读一块统计：补上「收益率」与单位，两个数字光念出来分不清")
    func tileLabel() {
        let tile = BinanceStatsPresentation.tiles(makeStats(total: 12.5))[0]
        #expect(BinanceStatsPresentation.tileLabel(tile) == "今日，收益率 +0.32%，+3.20 美元")
    }
}

/// 带数字或名字的几句话（`static func` 模板）：固定的句子由 `scripts/ios-app-strings.test.mjs` 对着 Web 守着，模板只能在这里守。
struct BinanceStatsMessagesTests {
    @Test("统计上面的一行")
    func capitalTemplate() {
        #expect(
            BinanceStatsMessages.capital(current: "1,012.50", start: "1,000.00")
                == "当前资金 1,012.50 美元，起始 1,000.00 美元")
    }
}
