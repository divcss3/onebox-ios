import OneBoxDesign
import Testing

@testable import ToolFund

/// 拖动读数用的横坐标换算，守着与 `ChartGeometry.index`（`.spread`）一致。
struct FundChartScrubTests {
    @Test("贴左是第一个点，贴右是最后一个点")
    func edges() {
        #expect(FundChartScrub.nearestDayIndex(atX: 0, plotWidth: 300, count: 5) == 0)
        #expect(FundChartScrub.nearestDayIndex(atX: 300, plotWidth: 300, count: 5) == 4)
    }

    @Test("中间的点取最近的一格")
    func middle() {
        let width = 400.0
        let count = 5
        let third = ChartGeometry.fraction(of: 2, count: count, layout: .spread) * width
        #expect(FundChartScrub.nearestDayIndex(atX: third, plotWidth: width, count: count) == 2)
    }

    @Test("只有一天时永远是 0")
    func singleDay() {
        #expect(FundChartScrub.nearestDayIndex(atX: 50, plotWidth: 100, count: 1) == 0)
    }

    @Test("没有点或宽度是 0 时得不到下标")
    func invalid() {
        #expect(FundChartScrub.nearestDayIndex(atX: 10, plotWidth: 0, count: 3) == nil)
        #expect(FundChartScrub.nearestDayIndex(atX: 10, plotWidth: 100, count: 0) == nil)
    }
}
