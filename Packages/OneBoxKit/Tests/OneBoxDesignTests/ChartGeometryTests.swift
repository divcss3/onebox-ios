import Testing

@testable import OneBoxDesign

@Suite("ChartGeometry")
struct ChartGeometryTests {
    private func series(
        _ id: String, _ values: [Double?], color: ChartColor = .accent, fill: Bool = false
    ) -> ChartSeries {
        ChartSeries(id: id, label: id, color: color, values: values, fill: fill)
    }

    // MARK: 线段

    @Test("连续有读数的格子是一段线，每个点的 x 是格子序号")
    func aContinuousRunIsOneLine() {
        let runs = ChartGeometry.lines(for: [series("cpu", [1, 2, 3])], stacked: false)

        #expect(runs.count == 1)
        #expect(runs[0].points == [ChartPoint(x: 0, y: 1), ChartPoint(x: 1, y: 2), ChartPoint(x: 2, y: 3)])
        #expect(runs[0].color == .accent)
    }

    @Test("缺读数的格子把线断开，断开的两段各画各的：不拿直线连过去冒充有数据")
    func aGapBreaksTheLine() {
        let runs = ChartGeometry.lines(for: [series("cpu", [1, 2, nil, nil, 5, 6, 7])], stacked: false)

        #expect(runs.map(\.points.count) == [2, 3])
        #expect(runs[0].points.last == ChartPoint(x: 1, y: 2))
        #expect(runs[1].points.first == ChartPoint(x: 4, y: 5))
        #expect(Set(runs.map(\.id)).count == 2, "每一段有自己的编号")
    }

    @Test("只有一个点的段画不出线，丢掉；全是空的曲线没有线段")
    func anIsolatedPointAndAnEmptySeriesDrawNothing() {
        let runs = ChartGeometry.lines(
            for: [series("a", [nil, 3, nil, 4, 5]), series("b", [nil, nil, nil])], stacked: false)

        #expect(runs.count == 1)
        #expect(runs[0].points.map(\.x) == [3, 4])
    }

    @Test("每条曲线保留自己的颜色与顺序")
    func eachSeriesKeepsItsColor() {
        let runs = ChartGeometry.lines(
            for: [series("a", [1, 2], color: .accent), series("b", [3, 4], color: .success)], stacked: false)

        #expect(runs.map(\.color) == [.accent, .success])
        #expect(runs.map(\.points.first?.y) == [1, 3])
    }

    // MARK: 叠加

    @Test("叠加时每条线画在它与下面各条之和的高度上：缓存叠在已用上面")
    func stackedLinesRideOnTheOnesBelow() {
        let runs = ChartGeometry.lines(
            for: [series("used", [40, 50]), series("cache", [10, 20])], stacked: true)

        #expect(runs[0].points.map(\.y) == [40, 50])
        #expect(runs[1].points.map(\.y) == [50, 70])
    }

    @Test("叠加时下面一层缺读数的格子不占高度，上面那层仍画在自己的读数上")
    func aMissingLowerLayerTakesNoHeight() {
        let runs = ChartGeometry.lines(
            for: [series("used", [40, nil, 50]), series("cache", [10, 10, 10])], stacked: true)

        let cache = runs.first { $0.id.hasPrefix("cache") }
        #expect(cache?.points.map(\.y) == [50, 10, 60])
    }

    @Test("叠加时这条线自己没有读数的格子仍然断开")
    func aStackedSeriesStillBreaksWhereItHasNoReading() {
        let runs = ChartGeometry.lines(
            for: [series("used", [40, 40, 40, 40]), series("cache", [10, nil, 10, 10])], stacked: true)

        let cache = runs.filter { $0.id.hasPrefix("cache") }
        #expect(cache.count == 1, "第一段只有一个点，丢掉")
        #expect(cache[0].points.map(\.x) == [2, 3])
    }

    // MARK: 色带

    @Test("不叠加时色带从 0 填到曲线；不要求填色的曲线没有色带")
    func bandsFillFromZeroAndOnlyWhereAsked() {
        let bands = ChartGeometry.bands(
            for: [series("a", [10, 20], fill: true), series("b", [5, 6], fill: false)], stacked: false)

        #expect(bands.count == 1)
        #expect(
            bands[0].points == [ChartBandPoint(x: 0, lower: 0, upper: 10), ChartBandPoint(x: 1, lower: 0, upper: 20)])
    }

    @Test("叠加时第二层的色带填在第一层与它自己之间")
    func stackedBandsFillBetweenTheLayers() {
        let bands = ChartGeometry.bands(
            for: [series("used", [40, 50], fill: true), series("cache", [10, 20], fill: true)], stacked: true)

        #expect(bands.count == 2)
        #expect(bands[0].points.map(\.lower) == [0, 0])
        #expect(bands[0].points.map(\.upper) == [40, 50])
        #expect(bands[1].points.map(\.lower) == [40, 50])
        #expect(bands[1].points.map(\.upper) == [50, 70])
    }

    @Test("色带随缺读数的格子断开，只有一格的碎片不画")
    func bandsBreakAtGaps() {
        let bands = ChartGeometry.bands(for: [series("a", [1, nil, 2, 3, nil, 4], fill: true)], stacked: false)

        #expect(bands.count == 1)
        #expect(bands[0].points.map(\.x) == [2, 3])
    }

    // MARK: 横轴刻度

    @Test("三百格取四个：首、尾与两个均分点；两个就是首尾")
    func tickIndicesSpreadEvenly() {
        #expect(ChartGeometry.tickIndices(count: 300, limit: 4) == [0, 100, 199, 299])
        #expect(ChartGeometry.tickIndices(count: 300, limit: 2) == [0, 299])
    }

    @Test("格子比上限少就全写，不重复")
    func fewCellsAreAllShownOnce() {
        #expect(ChartGeometry.tickIndices(count: 3, limit: 4) == [0, 1, 2])
        #expect(ChartGeometry.tickIndices(count: 2, limit: 4) == [0, 1])
    }

    @Test("只有一格或上限不够两个时只写第一格；没有格子就没有刻度")
    func degenerateCounts() {
        #expect(ChartGeometry.tickIndices(count: 1, limit: 4) == [0])
        #expect(ChartGeometry.tickIndices(count: 300, limit: 1) == [0])
        #expect(ChartGeometry.tickIndices(count: 0, limit: 4).isEmpty)
        #expect(ChartGeometry.tickIndices(count: 300, limit: 0).isEmpty)
    }

    @Test("日期标签太长时自动少写几个：四个摆不下就退成首尾加中间三个")
    func axisTicksDropsLabelsThatWouldOverlap() {
        let labels = Array(repeating: 72.6, count: 2016)
        let ticks = ChartGeometry.axisTicks(
            count: 2016, limit: 4, layout: .spread, labelWidths: labels, plotWidth: 300, gap: 8)

        #expect(ticks.count == 3)
        #expect(ticks.first == 0)
        #expect(ticks.last == 2015)
    }

    @Test("标签短、摆得下时四个刻度都留着")
    func axisTicksKeepsAllThatFit() {
        let labels = Array(repeating: 25.0, count: 300)
        let ticks = ChartGeometry.axisTicks(
            count: 300, limit: 4, layout: .spread, labelWidths: labels, plotWidth: 300, gap: 8)

        #expect(ticks == ChartGeometry.tickIndices(count: 300, limit: 4))
    }

    @Test("窄到三个都放不下时只写首尾两个，仍按贴边对齐算")
    func axisTicksFallsBackToTheEnds() {
        let labels = Array(repeating: 120.0, count: 2016)
        let ticks = ChartGeometry.axisTicks(
            count: 2016, limit: 4, layout: .spread, labelWidths: labels, plotWidth: 300, gap: 8)

        #expect(ticks == [0, 2015])
    }

    @Test("柱图按每根柱子的正中摆字：四个摆不下就退成首尾两个；连一个都放不下时仍留第一格")
    func axisTicksForCenteredLayout() {
        let labels = Array(repeating: 44.0, count: 4)
        let ticks = ChartGeometry.axisTicks(
            count: 4, limit: 4, layout: .centered, labelWidths: labels, plotWidth: 200, gap: 8)
        #expect(ticks == [0, 3])

        let impossible = ChartGeometry.axisTicks(
            count: 4, limit: 4, layout: .centered, pinsEnds: true, labelWidths: labels, plotWidth: 10, gap: 8)
        #expect(impossible == [0])
    }

    // MARK: 点一下选读数

    @Test("横坐标按绘图区宽度线性换成时间格，四舍五入")
    func indexFollowsThePlotLinearly() {
        #expect(ChartGeometry.index(atX: 0, plotWidth: 299, count: 300) == 0)
        #expect(ChartGeometry.index(atX: 299, plotWidth: 299, count: 300) == 299)
        #expect(ChartGeometry.index(atX: 149.5, plotWidth: 299, count: 300) == 150, "正中间的 149.5 进位到 150")
        #expect(ChartGeometry.index(atX: 100, plotWidth: 299, count: 300) == 100)
        #expect(ChartGeometry.index(atX: 1, plotWidth: 400, count: 5) == 0, "离第 0 格比离第 1 格近")
        #expect(ChartGeometry.index(atX: 60, plotWidth: 400, count: 5) == 1)
    }

    @Test("落在绘图区两端之外的坐标取到首尾格，不会越界")
    func indexClampsToTheEnds() {
        #expect(ChartGeometry.index(atX: -40, plotWidth: 300, count: 300) == 0, "在 Y 轴文字的位置上")
        #expect(ChartGeometry.index(atX: 900, plotWidth: 300, count: 300) == 299, "在右边界之外")
    }

    @Test("只有一格时总是第 0 格；没有格子、量不出宽度或坐标不是数时没有结果")
    func indexDegenerateInputs() {
        #expect(ChartGeometry.index(atX: 50, plotWidth: 100, count: 1) == 0)
        #expect(ChartGeometry.index(atX: 50, plotWidth: 100, count: 0) == nil)
        #expect(ChartGeometry.index(atX: 50, plotWidth: 0, count: 300) == nil)
        #expect(ChartGeometry.index(atX: 50, plotWidth: -3, count: 300) == nil)
        #expect(ChartGeometry.index(atX: .nan, plotWidth: 100, count: 300) == nil)
        #expect(ChartGeometry.index(atX: .infinity, plotWidth: 100, count: 300) == nil)
    }

    // MARK: 柱图的布局

    @Test("折线的格子铺满绘图区：第一格贴着左边，最后一格贴着右边")
    func spreadFractions() {
        #expect(ChartGeometry.fraction(of: 0, count: 5, layout: .spread) == 0)
        #expect(ChartGeometry.fraction(of: 1, count: 5, layout: .spread) == 0.25)
        #expect(ChartGeometry.fraction(of: 4, count: 5, layout: .spread) == 1)
        #expect(ChartGeometry.fraction(of: 0, count: 1, layout: .spread) == 0, "只有一格时放在左边，不除以零")
        #expect(ChartGeometry.fraction(of: 0, count: 0, layout: .spread) == 0)
    }

    @Test("柱图每根柱子占一个等分，位置在各自那一份的正中")
    func centeredFractions() {
        #expect(ChartGeometry.fraction(of: 0, count: 4, layout: .centered) == 0.125)
        #expect(ChartGeometry.fraction(of: 3, count: 4, layout: .centered) == 0.875)
        #expect(ChartGeometry.fraction(of: 0, count: 1, layout: .centered) == 0.5)
        #expect(ChartGeometry.fraction(of: 0, count: 0, layout: .centered) == 0)
    }

    @Test("柱图的横坐标落在哪一等分里就是哪一根，等分的边界归后一根，两端之外取首尾")
    func centeredIndexIsTheSliceTheTapFellIn() {
        #expect(ChartGeometry.index(atX: 0, plotWidth: 400, count: 4, layout: .centered) == 0)
        #expect(ChartGeometry.index(atX: 99, plotWidth: 400, count: 4, layout: .centered) == 0)
        #expect(ChartGeometry.index(atX: 100, plotWidth: 400, count: 4, layout: .centered) == 1, "边界归后一根")
        #expect(ChartGeometry.index(atX: 399, plotWidth: 400, count: 4, layout: .centered) == 3)
        #expect(ChartGeometry.index(atX: 400, plotWidth: 400, count: 4, layout: .centered) == 3, "最右端不越界")
        #expect(ChartGeometry.index(atX: -5, plotWidth: 400, count: 4, layout: .centered) == 0)
        #expect(ChartGeometry.index(atX: 900, plotWidth: 400, count: 4, layout: .centered) == 3)
        #expect(ChartGeometry.index(atX: 50, plotWidth: 100, count: 1, layout: .centered) == 0)
        #expect(ChartGeometry.index(atX: 50, plotWidth: 100, count: 0, layout: .centered) == nil)
    }

    @Test("字摆在哪、点哪根选哪根必须是同一套算法：某一格正中的坐标换回的就是它自己")
    func fractionAndIndexAreInverses() {
        for layout in [AxisLayout.spread, .centered] {
            for count in [2, 5, 12, 30, 31] {
                for index in 0..<count {
                    let x = ChartGeometry.fraction(of: index, count: count, layout: layout) * 600
                    #expect(
                        ChartGeometry.index(atX: x, plotWidth: 600, count: count, layout: layout) == index,
                        "\(layout) 铺法下 \(count) 格里的第 \(index) 格")
                }
            }
        }
    }
}
