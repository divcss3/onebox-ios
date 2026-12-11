import Foundation
import Testing

@testable import ToolBinance

/// 「收益」卡上的文字逐条对应 Web 的 `StatsCard.vue` 与 `PnlCalendar.vue`：同一份数据，两个客户端写出同一串字。
struct BinanceStatsPresentationTests {
    // MARK: 统计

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

    // MARK: 一天的明细

    @Test("一天的明细：日期、带号的净盈亏、带号的收益率")
    func dayDetail() {
        #expect(
            BinanceStatsPresentation.dayDetail(label: "2026-12-01", pnl: 8.45, ratio: 0.0085)
                == "2026-12-01：+8.45 美元，收益率 +0.85%")
        #expect(
            BinanceStatsPresentation.dayDetail(label: "2026-12-02", pnl: -22.18, ratio: -0.0219)
                == "2026-12-02：-22.18 美元，收益率 -2.19%")
        #expect(
            BinanceStatsPresentation.dayDetail(label: "2026-12-05", pnl: 0, ratio: 0)
                == "2026-12-05：0.00 美元，收益率 0.00%", "零不带号")
    }

    @Test("读屏软件读月历里的一格：有流水的读明细，其余只读日期，今天补一句")
    func cellLabels() {
        let cells = BinanceCalendar.monthCells(
            year: 2026, month: 12, today: "2026-12-08", first: "2026-10-12",
            byDate: BinanceCalendar.dayMap([
                makeDay("2026-12-03", -32.89, ratio: -0.0329), makeDay("2026-12-08", 12.34),
            ]))
        func label(_ day: Int) -> String {
            guard let cell = cells.first(where: { $0.day == day }) else { return "" }
            return BinanceStatsPresentation.cellLabel(cell)
        }
        #expect(label(3) == "2026-12-03：-32.89 美元，收益率 -3.29%")
        #expect(label(5) == "2026-12-05", "没有流水的一天只读日期")
        #expect(label(8) == "2026-12-08：+12.34 美元，收益率 +1.23%（今天）")
        #expect(label(9) == "2026-12-09", "今天之后的日子也只读日期")

        let blankToday = BinanceCalendar.monthCells(
            year: 2026, month: 12, today: "2026-12-08", first: "2026-10-12", byDate: [:])
        #expect(blankToday.first { $0.isToday }.map(BinanceStatsPresentation.cellLabel) == "2026-12-08（今天）")
    }

    @Test("读屏软件读年历里的一个月：月份、盈亏的词、金额；没有流水的月份只读月份")
    func monthLabels() {
        #expect(
            BinanceStatsPresentation.monthLabel(BinanceYearMonth(month: 11, pnl: 185.4, ratio: 0.17)) == "11月 盈利 185.4")
        #expect(
            BinanceStatsPresentation.monthLabel(BinanceYearMonth(month: 3, pnl: -30.2, ratio: -0.02)) == "3月 亏损 30.2")
        #expect(
            BinanceStatsPresentation.monthLabel(BinanceYearMonth(month: 5, pnl: 0.04, ratio: 0)) == "5月 0.0",
            "读作 0.0 的不说盈亏")
        #expect(BinanceStatsPresentation.monthLabel(BinanceYearMonth(month: 12, pnl: nil, ratio: nil)) == "12月")
    }

    // MARK: 合计

    @Test("合计：盈利，金额与收益率取绝对值、红色")
    func profitSummary() {
        let period = BinancePeriod(label: "2026-11", pnl: 185.4, opening: 1095.3, ratio: 185.4 / 1095.3)
        let summary = BinanceStatsPresentation.summary(period, title: "2026-11")
        #expect(
            summary
                == .figures(
                    lead: "2026-11 合计盈利 ", amount: "185.40", middle: " 美元，收益率 ", ratio: "16.93%", tone: .rise))
        #expect(summary.text == "2026-11 合计盈利 185.40 美元，收益率 16.93%")
    }

    @Test("合计：亏损，数字不带负号，由「亏损」这个词与绿色来说")
    func lossSummary() {
        let period = BinancePeriod(label: "2026-12", pnl: -30.2, opening: 1280.7, ratio: -30.2 / 1280.7)
        let summary = BinanceStatsPresentation.summary(period, title: "2026-12")
        #expect(
            summary
                == .figures(
                    lead: "2026-12 合计亏损 ", amount: "30.20", middle: " 美元，收益率 ", ratio: "2.36%", tone: .fall))
        #expect(summary.text == "2026-12 合计亏损 30.20 美元，收益率 2.36%")
    }

    @Test("合计：年视图的标题是年份")
    func yearSummary() {
        let period = BinancePeriod(label: "2026", pnl: 250.5, opening: 1000, ratio: 0.2505)
        #expect(BinanceStatsPresentation.summary(period, title: "2026年").text == "2026年 合计盈利 250.50 美元，收益率 25.05%")
    }

    @Test("词与颜色按格子里一位小数的口径：0.04 美元的合计照实写出，却不说盈利也不上色")
    func tinySummary() {
        let period = BinancePeriod(label: "2026-11", pnl: 0.04, opening: 1000, ratio: 0.00004)
        let summary = BinanceStatsPresentation.summary(period, title: "2026-11")
        #expect(
            summary
                == .figures(lead: "2026-11 合计 ", amount: "0.04", middle: " 美元，收益率 ", ratio: "0.00%", tone: .neutral))
        #expect(summary.text == "2026-11 合计 0.04 美元，收益率 0.00%")
    }

    @Test("这一页没有交易记录：说一句，不写零")
    func noTrades() {
        let summary = BinanceStatsPresentation.summary(nil, title: "2026-12")
        #expect(summary == .noTrades("2026-12 没有交易记录。"))
        #expect(summary.text == "2026-12 没有交易记录。")
    }
}

/// 带数字或名字的几句话（`static func` 模板）：固定的句子由 `scripts/ios-app-strings.test.mjs` 对着 Web 守着，模板只能在这里守。
struct BinanceStatsMessagesTests {
    @Test("月视图的标题：月份补成两位，也是找这个月合计时用的标签")
    func monthTitle() {
        #expect(BinanceStatsMessages.monthTitle(year: 2026, month: 3) == "2026-03")
        #expect(BinanceStatsMessages.monthTitle(year: 2026, month: 9) == "2026-09")
        #expect(BinanceStatsMessages.monthTitle(year: 2026, month: 10) == "2026-10")
        #expect(BinanceStatsMessages.monthTitle(year: 2026, month: 12) == "2026-12")
    }

    @Test("年视图的标题与月份的名字")
    func yearTitleAndMonthName() {
        #expect(BinanceStatsMessages.yearTitle(year: 2026) == "2026年")
        #expect(BinanceStatsMessages.monthName(1) == "1月")
        #expect(BinanceStatsMessages.monthName(11) == "11月")
    }

    @Test("星期从周一排到周日")
    func weekdays() {
        #expect(BinanceStatsMessages.weekdays == ["一", "二", "三", "四", "五", "六", "日"])
    }

    @Test("统计上面的一行、合计与明细的模板")
    func templates() {
        #expect(
            BinanceStatsMessages.capital(current: "1,012.50", start: "1,000.00")
                == "当前资金 1,012.50 美元，起始 1,000.00 美元")
        #expect(BinanceStatsMessages.summaryLead(title: "2026-11", sense: "盈利") == "2026-11 合计盈利 ")
        #expect(BinanceStatsMessages.summaryLead(title: "2026-11", sense: "") == "2026-11 合计 ")
        #expect(BinanceStatsMessages.noTrades(title: "2026年") == "2026年 没有交易记录。")
        #expect(
            BinanceStatsMessages.dayDetail(date: "2026-12-01", amount: "+8.45", ratio: "+0.85%")
                == "2026-12-01：+8.45 美元，收益率 +0.85%")
    }
}
