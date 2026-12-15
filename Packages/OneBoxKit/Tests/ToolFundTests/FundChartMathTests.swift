import Testing

@testable import ToolFund

/// 曲线数学逐条对应 Web 的 `chart.ts`，向量取自 `chart.test.ts`。
struct FundChartMathTests {
    // MARK: 整齐的刻度

    @Test("刻度落在区间里面的整数倍上，至多四条")
    func niceTicks() {
        #expect(FundChartMath.niceTicks(min: -480, max: 1260) == [0, 500, 1000])
        #expect(FundChartMath.niceTicks(min: 0, max: 100) == [0, 50, 100])
        #expect(FundChartMath.niceTicks(min: 8, max: 10) == [8, 9, 10])
        #expect(FundChartMath.niceTicks(min: -3.2, max: 1.9) == [-2, 0])
        #expect(FundChartMath.niceTicks(min: 12_000, max: 98_000) == [20_000, 40_000, 60_000, 80_000])
    }

    @Test("小数的步长不带浮点尾巴")
    func fractionalStepsAreClean() {
        #expect(FundChartMath.niceTicks(min: 0.02, max: 0.2) == [0.05, 0.1, 0.15, 0.2])
    }

    @Test("刚好落在端点上的刻度不能因为浮点误差丢掉：0.3 / 0.1 在浮点里是 2.9999999999999996")
    func ticksOnTheEndsSurvive() {
        #expect(FundChartMath.niceTicks(min: 0, max: 0.3) == [0, 0.1, 0.2, 0.3])
        #expect(FundChartMath.niceTicks(min: 0.1, max: 0.3) == [0.1, 0.2, 0.3])
    }

    @Test("区间里有零就一定有零，而且不是负零")
    func zeroIsAlwaysThereAndNeverNegative() {
        for (low, high) in [(-480.0, 1260.0), (-0.4, 0.9), (-5000.0, 20_000.0)] {
            let ticks = FundChartMath.niceTicks(min: low, max: high)
            #expect(ticks.contains { $0 == 0 && $0.sign == .plus }, "\(low)...\(high)")
            #expect(!ticks.contains { $0 == 0 && $0.sign == .minus })
        }
    }

    @Test("任何区间都至少有一条刻度")
    func neverWithoutATick() {
        for (low, high) in [(5.9, 14.1), (0.61, 1.39), (1.2, 1.4), (0.0004, 0.0009), (-1e9, 3e9)] {
            #expect(!FundChartMath.niceTicks(min: low, max: high).isEmpty, "\(low)...\(high)")
        }
    }

    @Test("区间是平的或坏的：没有刻度")
    func brokenRanges() {
        #expect(FundChartMath.niceTicks(min: 5, max: 5).isEmpty)
        #expect(FundChartMath.niceTicks(min: .nan, max: 5).isEmpty)
        #expect(FundChartMath.niceTicks(min: 1, max: .infinity).isEmpty)
        #expect(FundChartMath.niceTicks(min: 5, max: 1).isEmpty)
    }

    @Test("数大到装不进整数的时候不标刻度，也不崩")
    func hugeNumbersDoNotCrash() {
        #expect(FundChartMath.niceTicks(min: -.greatestFiniteMagnitude, max: .greatestFiniteMagnitude).isEmpty)
        #expect(FundChartMath.niceTicks(min: 1e300, max: 1e300 + 1e290).count <= 4)
    }

    @Test("离谱的偏移：整数倍超过一千万亿就不标刻度，宁可空着也不标一串没有意义的数")
    func absurdOffsetHasNoTicks() {
        #expect(FundChartMath.niceTicks(min: 1e25, max: 1e25 + 1e10).isEmpty)
    }

    // MARK: 纵轴的范围

    @Test("纵轴上下各多留跨度的 8%")
    func domainHasGrace() {
        let domain = FundChartMath.domain(of: [10, 110, 60])
        #expect(abs(domain.lowerBound - 2) < 1e-9)
        #expect(abs(domain.upperBound - 118) < 1e-9)
    }

    @Test("所有数相等：先往两边各展开 1，范围的宽度不是零")
    func flatDomainIsWidened() {
        let domain = FundChartMath.domain(of: [5, 5, 5])
        #expect(domain.lowerBound < 4 && domain.upperBound > 6)
        #expect(domain.contains(5))
    }

    @Test("没有数据也有一个说得通的范围")
    func emptyDomain() {
        let domain = FundChartMath.domain(of: [])
        #expect(domain.lowerBound < domain.upperBound)
        #expect(domain == -1...1, "零在中间，两边对称")
    }

    @Test("chartDomain 在基础留白之外再给气泡留出纵向空间")
    func chartDomainPadsForBubbles() {
        let plain = FundChartMath.domain(of: [-100, 50])
        let padded = FundChartMath.chartDomain(of: [-100, 50], plotHeight: 200, bubbleHeight: 40)
        #expect(padded.lowerBound < plain.lowerBound)
        #expect(padded.upperBound > plain.upperBound)
    }

    // MARK: 高低点

    @Test("最高点与最低点各一个，并列取第一个")
    func extrema() {
        #expect(FundChartMath.extremaIndices(of: [1, 5, 3, 5, -2, -2]) == [1, 4])
        #expect(FundChartMath.extremaIndices(of: [0, 3, 1]) == [1, 0])
    }

    @Test("两个是同一个点（整条线是平的）只标一个；不足两个点不标")
    func extremaDegenerate() {
        #expect(FundChartMath.extremaIndices(of: [4, 4, 4]) == [0])
        #expect(FundChartMath.extremaIndices(of: [4]).isEmpty)
        #expect(FundChartMath.extremaIndices(of: []).isEmpty)
    }

    // MARK: 按零线分段

    @Test("全在零线以上：一段，红")
    func allRise() {
        let runs = FundChartMath.runs(of: [1, 2, 3])
        #expect(runs.count == 1)
        #expect(runs[0].isRise)
        #expect(runs[0].points == [SignedPoint(x: 0, y: 1), SignedPoint(x: 1, y: 2), SignedPoint(x: 2, y: 3)])
    }

    @Test("全在零线以下：一段，绿")
    func allFall() {
        let runs = FundChartMath.runs(of: [-1, -2])
        #expect(runs.count == 1)
        #expect(!runs[0].isRise)
    }

    @Test("穿过零线：在交点处切开，前后两段共用这个端点，颜色恰好在零线处换")
    func crossing() {
        // -1 到 3：交点在四分之一处，x = 0.25。
        let runs = FundChartMath.runs(of: [-1, 3, 5])
        #expect(runs.count == 2)
        #expect(!runs[0].isRise)
        #expect(runs[0].points == [SignedPoint(x: 0, y: -1), SignedPoint(x: 0.25, y: 0)])
        #expect(runs[1].isRise)
        #expect(runs[1].points == [SignedPoint(x: 0.25, y: 0), SignedPoint(x: 1, y: 3), SignedPoint(x: 2, y: 5)])
    }

    @Test("由涨转跌也在交点处切开")
    func crossingDownwards() {
        let runs = FundChartMath.runs(of: [4, -4])
        #expect(runs.count == 2)
        #expect(runs[0].isRise)
        #expect(runs[0].points == [SignedPoint(x: 0, y: 4), SignedPoint(x: 0.5, y: 0)])
        #expect(!runs[1].isRise)
        #expect(runs[1].points == [SignedPoint(x: 0.5, y: 0), SignedPoint(x: 1, y: -4)])
    }

    @Test("零算涨，与 Web 的 `value >= 0` 一致；恰好落在零线上的点不重复")
    func zeroCountsAsRise() {
        let runs = FundChartMath.runs(of: [-2, 0, 2])
        #expect(runs.count == 2)
        #expect(runs[0].points == [SignedPoint(x: 0, y: -2), SignedPoint(x: 1, y: 0)])
        #expect(!runs[0].isRise)
        #expect(runs[1].points == [SignedPoint(x: 1, y: 0), SignedPoint(x: 2, y: 2)])
        #expect(runs[1].isRise)
    }

    @Test("全是零的平线算涨（红）；在零线上走一阵再往下，走在零线上的那段仍是涨")
    func flatZeroLineIsRise() {
        let flat = FundChartMath.runs(of: [0, 0, 0])
        #expect(flat.count == 1)
        #expect(flat[0].isRise)
        #expect(flat[0].points == [SignedPoint(x: 0, y: 0), SignedPoint(x: 1, y: 0), SignedPoint(x: 2, y: 0)])

        let runs = FundChartMath.runs(of: [0, 0, -3])
        #expect(runs.map(\.isRise) == [true, false])
        #expect(runs[0].points == [SignedPoint(x: 0, y: 0), SignedPoint(x: 1, y: 0)])
        #expect(runs[1].points == [SignedPoint(x: 1, y: 0), SignedPoint(x: 2, y: -3)])
    }

    @Test("从零线上起、往下走：整段是绿，起点不单独成一段")
    func startingOnTheZeroLine() {
        let runs = FundChartMath.runs(of: [0, -5])
        #expect(runs.count == 1)
        #expect(!runs[0].isRise)
        #expect(runs[0].points == [SignedPoint(x: 0, y: 0), SignedPoint(x: 1, y: -5)])
    }

    @Test("来回穿过几次：每次都切开，段的编号各不相同")
    func zigzag() {
        let runs = FundChartMath.runs(of: [1, -1, 1, -1])
        #expect(runs.map(\.isRise) == [true, false, true, false])
        #expect(Set(runs.map(\.id)).count == runs.count)
        // 每段两头都在 0 上（首尾两段只有一头）。
        #expect(runs[1].points.first?.y == 0 && runs[1].points.last?.y == 0)
    }

    @Test("一个点画不成线：没有段；空数据也没有")
    func degenerateRuns() {
        #expect(FundChartMath.runs(of: [3]).isEmpty)
        #expect(FundChartMath.runs(of: []).isEmpty)
    }

    @Test("每段的点横坐标递增，不重复")
    func xIsStrictlyIncreasing() {
        let runs = FundChartMath.runs(of: [-3, -1, 2, 5, -4, -2, 0, 3])
        for run in runs {
            let xs = run.points.map(\.x)
            #expect(xs == xs.sorted() && Set(xs).count == xs.count, "段 \(run.id)")
        }
    }

    // MARK: 刻度数字让开圆点

    /// 一条在 y = 100 的虚线，数字 12 高、离线 2、从 x = 0 起 40 宽：上方占 86 ... 98，下方占 102 ... 114。
    private func side(dots: [(x: Double, y: Double)]) -> FundChartMath.TickLabelSide {
        FundChartMath.tickLabelSide(
            gridY: 100, leftX: 0, labelWidth: 40, labelHeight: 12, lift: 2, dots: dots, dotRadius: 4)
    }

    @Test("没有圆点挡着：数字写在虚线上方")
    func tickLabelDefaultsToAbove() {
        #expect(side(dots: []) == .above)
    }

    @Test("圆点落在数字上方的那一块里：挪到虚线下面")
    func tickLabelMovesBelowWhenADotCoversIt() {
        #expect(side(dots: [(x: 0, y: 90)]) == .below)
    }

    @Test("圆点骑在虚线上，上下都压到：不写")
    func tickLabelHidesWhenBothSidesAreCovered() {
        #expect(side(dots: [(x: 0, y: 100)]) == .hidden)
    }

    @Test("圆点在数字的右边或离得远：不用让")
    func tickLabelIgnoresDotsOutsideItsBox() {
        #expect(side(dots: [(x: 60, y: 92)]) == .above)
        #expect(side(dots: [(x: 0, y: 60)]) == .above)
        #expect(side(dots: [(x: 0, y: 140)]) == .above)
    }

    @Test("圆点只压着下方那一块：数字仍在上方")
    func tickLabelStaysAboveWhenOnlyTheBelowSideIsCovered() {
        #expect(side(dots: [(x: 0, y: 112)]) == .above)
    }
}
