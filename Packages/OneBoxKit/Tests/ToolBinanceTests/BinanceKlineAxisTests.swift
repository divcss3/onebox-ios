import Testing

@testable import ToolBinance

/// 横轴刻度抽稀与十字光标价格换算：纯数据，不用界面也能测。
@Suite
struct BinanceKlineAxisTests {
    // MARK: 横轴刻度

    @Test("四小时的长标签在手机宽度里摆不下四个，退成首、中、尾三个")
    func longLabelsUseThreeTicks() {
        let width = 72.6
        let widths = Array(repeating: width, count: 63)
        let ticks = BinanceKlineAxis.ticks(
            barCount: 60, slots: 63, labelWidths: widths, plotWidth: 285, gap: 8, limit: 4)
        #expect(ticks == [0, 30, 59])
    }

    @Test("分钟的短标签摆得下四个：仍按首尾与两个均分点写")
    func shortLabelsKeepFourTicks() {
        let width = 33.0
        let widths = Array(repeating: width, count: 63)
        let ticks = BinanceKlineAxis.ticks(
            barCount: 60, slots: 63, labelWidths: widths, plotWidth: 285, gap: 8, limit: 4)
        #expect(ticks == [0, 20, 39, 59])
    }

    @Test("更窄的图里长标签只留首尾两个；再窄就只剩第一个")
    func narrowerPlotDropsMoreTicks() {
        let width = 72.6
        let widths = Array(repeating: width, count: 63)
        #expect(
            BinanceKlineAxis.ticks(
                barCount: 60, slots: 63, labelWidths: widths, plotWidth: 240, gap: 8, limit: 4) == [0, 59])
        #expect(
            BinanceKlineAxis.ticks(
                barCount: 60, slots: 63, labelWidths: widths, plotWidth: 150, gap: 8, limit: 4) == [0])
    }

    @Test("没有 K 线、没有宽度或没有格子就没有刻度")
    func degenerateInputs() {
        #expect(
            BinanceKlineAxis.ticks(
                barCount: 0, slots: 0, labelWidths: [], plotWidth: 285, gap: 8, limit: 4
            ).isEmpty)
        #expect(
            BinanceKlineAxis.ticks(
                barCount: 60, slots: 63, labelWidths: [], plotWidth: 0, gap: 8, limit: 4
            ).isEmpty)
        #expect(
            BinanceKlineAxis.ticks(
                barCount: 60, slots: 63, labelWidths: [], plotWidth: 285, gap: 8, limit: 0
            ).isEmpty)
    }

    // MARK: 价格换算

    @Test("从顶到底是最高价到最低价，超出两端收在端点上")
    func priceMapsTopToBottom() {
        let domain = 100.0...200.0
        #expect(BinanceKlineAxis.price(atFractionFromTop: 0, in: domain) == 200)
        #expect(BinanceKlineAxis.price(atFractionFromTop: 0.5, in: domain) == 150)
        #expect(BinanceKlineAxis.price(atFractionFromTop: 1, in: domain) == 100)
        #expect(BinanceKlineAxis.price(atFractionFromTop: -1, in: domain) == 200)
        #expect(BinanceKlineAxis.price(atFractionFromTop: 2, in: domain) == 100)
    }

    @Test("价格换回纵向比例，与 price 互为反函数；域没有跨度时落在正中")
    func fractionIsTheInverseOfPrice() {
        let domain = 100.0...200.0
        #expect(BinanceKlineAxis.fractionFromTop(of: 200, in: domain) == 0)
        #expect(BinanceKlineAxis.fractionFromTop(of: 150, in: domain) == 0.5)
        #expect(BinanceKlineAxis.fractionFromTop(of: 100, in: domain) == 1)
        #expect(BinanceKlineAxis.fractionFromTop(of: 250, in: domain) == 0)
        #expect(BinanceKlineAxis.fractionFromTop(of: 50, in: domain) == 1)
        let price = BinanceKlineAxis.price(atFractionFromTop: 0.3, in: domain)
        #expect(abs(BinanceKlineAxis.fractionFromTop(of: price, in: domain) - 0.3) < 1e-9)
        #expect(BinanceKlineAxis.fractionFromTop(of: 5, in: 5...5) == 0.5)
    }
}
