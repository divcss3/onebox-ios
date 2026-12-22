import Foundation
import Testing

@testable import ToolBinance

/// 顶部总余额卡里收益区域的文字逐条对应 Web 的 `BalanceCard.vue`：同一份数据，两个客户端写出同一串字。
struct BinanceStatsPresentationTests {
    @Test("四块统计：今日、本月、本年、累计，金额带 $、收益率带正负号")
    func tiles() {
        let tiles = BinanceStatsPresentation.tiles(makeStats(total: 12.5))
        #expect(tiles.map(\.key) == [.today, .month, .year, .total])
        #expect(tiles.map(\.id) == [.today, .month, .year, .total])
        #expect(tiles.map(\.label) == ["今日", "本月", "本年", "累计"])
        #expect(tiles.map(\.ratio) == ["+0.32%", "+1.25%", "+1.25%", "+1.25%"])
        #expect(tiles.map(\.amount) == ["+$3.20", "+$12.50", "+$12.50", "+$12.50"])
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
        #expect(tiles.map(\.amount) == ["$0.00", "$0.00", "$0.00", "-$10.00"])
        #expect(tiles.map(\.ratio) == ["0.00%", "0.00%", "0.00%", "-1.00%"])
        #expect(tiles.map(\.tone) == [.neutral, .neutral, .neutral, .fall])
        #expect(tiles.map(\.key) == [.today, .month, .year, .total])
    }

    @Test("读屏软件读一块统计：只念当前显示的那一项并补上单位")
    func tileLabel() {
        let tile = BinanceStatsPresentation.tiles(makeStats(total: 12.5))[0]
        #expect(BinanceStatsPresentation.tileLabel(tile, showPercent: false) == "今日，净盈亏 +$3.20")
        #expect(BinanceStatsPresentation.tileLabel(tile, showPercent: true) == "今日，收益率 +0.32%")
        #expect(BinanceStatsMessages.todayIncome == "今日收益")
    }
}
