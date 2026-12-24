import OneBoxDesign
import Testing

@testable import ToolMonitor

/// 图例的数值与读屏的一句话，对应 Web 的 `TrendCard.test.ts`。
@Suite("TrendLegend")
struct TrendLegendTests {
    private let percent: (Double) -> String = { MonitorFormat.percent($0) }

    private func line(_ id: String, _ label: String, _ values: [Double?], color: ChartColor = .accent) -> ChartSeries {
        ChartSeries(id: id, label: label, color: color, values: values)
    }

    @Test("没有选中时每条线写最新的读数，缺读数的末尾格子跳过")
    func theLatestReadingOfEachLine() {
        let items = TrendLegend.items(
            series: [line("a", "总使用率", [10, 20, nil]), line("b", "用户态", [1, 2, 3], color: .success)],
            format: percent)

        #expect(items.map(\.label) == ["总使用率", "用户态"])
        #expect(items.map(\.value) == ["20.0%", "3.0%"])
        #expect(items.map(\.color) == [.accent, .success])
    }

    @Test("一条线从来没有读数：写「—」")
    func aLineWithoutAnyReadingShowsADash() {
        let items = TrendLegend.items(series: [line("a", "负载", [nil, nil])], format: percent)

        #expect(items.map(\.value) == ["—"])
    }

    @Test("选中某一格：写那一格的读数；那一格缺读数写「—」，越界也一样")
    func aSelectedCellShowsItsOwnReading() {
        let series = [line("a", "总使用率", [10, nil, 30])]

        #expect(TrendLegend.items(series: series, format: percent, selection: 0).map(\.value) == ["10.0%"])
        #expect(TrendLegend.items(series: series, format: percent, selection: 1).map(\.value) == ["—"])
        #expect(TrendLegend.items(series: series, format: percent, selection: 9).map(\.value) == ["—"])
        #expect(TrendLegend.items(series: series, format: percent, selection: -1).map(\.value) == ["—"])
    }

    @Test("所有曲线都没有读数才算空：有一条有读数就不空")
    func emptyMeansNoReadingAnywhere() {
        #expect(TrendLegend.isEmpty([line("a", "x", [nil, nil]), line("b", "y", [])]))
        #expect(!TrendLegend.isEmpty([line("a", "x", [nil, nil]), line("b", "y", [nil, 1])]))
        #expect(TrendLegend.isEmpty([]))
    }

    @Test("读屏的一句话：图名、时间范围，再列每条线当前的读数")
    func theSpokenSummary() {
        let items = TrendLegend.items(
            series: [line("a", "总计", [10, 20]), line("b", "内核态", [1, 2])], format: percent)

        #expect(
            TrendLegend.summary(title: "CPU 使用率", window: "最近 5 分钟", items: items)
                == "CPU 使用率趋势（最近 5 分钟），当前：总计 20.0%，内核态 2.0%")
    }
}
