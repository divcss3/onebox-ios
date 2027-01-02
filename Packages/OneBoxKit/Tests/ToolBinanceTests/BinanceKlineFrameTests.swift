import Testing

@testable import ToolBinance

/// 此刻要画的那一屏：每根 K 线在第几格、均线上的点、纵轴的范围与横轴的字。纯数据，不用界面就能测。
@Suite
struct BinanceKlineFrameTests {
    /// frame 是整段 K 线往回翻了 `offset` 根之后的那一屏，均线按收盘价现算。
    private func frame(
        _ list: [BinanceCandle], offset: Int = 0, interval: BinanceKlineInterval = .minutes3
    ) -> BinanceKlineFrame {
        let closes = list.map(\.close)
        let averages = BinanceEMALine.allCases.map { BinanceEMA.series(closes, period: $0.period) }
        return BinanceKlineFrame(candles: list, averages: averages, offset: offset, interval: interval)
    }

    private func flat(_ price: Double, at index: Int = 0) -> BinanceCandle {
        BinanceCandle(
            openTime: klineStart + Int64(index) * klineStep, open: price, high: price, low: price, close: price,
            volume: 1, quoteVolume: 1)
    }

    // MARK: 格子

    @Test("没有 K 线：没有格子、没有字，纵轴 0 到 1")
    func empty() {
        let shown = frame([])
        #expect(shown.slots == 0)
        #expect(shown.bars.isEmpty)
        #expect(shown.labels.isEmpty)
        #expect(shown.yDomain == 0...1)
        #expect(shown.averages.count == 3)
        #expect(shown.averages.allSatisfy { $0.isEmpty })
    }

    @Test("贴着最新：最近 60 根依次放进前 60 格，后面 3 格是空的，字的个数等于格数")
    func latest() {
        let list = candles(0, 139)
        let shown = frame(list)
        #expect(shown.slots == 63)
        #expect(shown.bars.count == 60)
        #expect(shown.bars.map(\.slot) == Array(0..<60))
        #expect(shown.bars.first?.candle == list[80])
        #expect(shown.bars.last?.candle == list[139])
        #expect(shown.labels.count == 63)
        #expect(Array(shown.labels[60...]) == ["", "", ""])
        #expect(shown.labels[0] == BinanceKlineFormat.axisLabel(list[80].openTime, interval: .minutes3))
        #expect(shown.labels[59] == BinanceKlineFormat.axisLabel(list[139].openTime, interval: .minutes3))
    }

    @Test("往回翻 20 根：63 格全是 K 线，第 0 格是更早的那一根")
    func lookingBack() {
        let list = candles(0, 139)
        let shown = frame(list, offset: 20)
        #expect(shown.slots == 63)
        #expect(shown.bars.count == 63)
        #expect(shown.bars.first?.candle == list[60])
        #expect(shown.bars.last?.candle == list[122])
        #expect(shown.labels.allSatisfy { !$0.isEmpty })
    }

    @Test("只有 10 根：10 根加 3 格空；每根的格号就是它的下标")
    func fewBars() {
        let shown = frame(candles(0, 9))
        #expect(shown.slots == 13)
        #expect(shown.bars.map(\.slot) == Array(0..<10))
        #expect(shown.labels.count == 13)
    }

    @Test("按开盘时间找格子：在这一屏里就是它的格号，不在就是 nil")
    func slotOfOpenTime() {
        let list = candles(0, 139)
        let shown = frame(list)
        #expect(shown.slot(ofOpenTime: list[80].openTime) == 0)
        #expect(shown.slot(ofOpenTime: list[139].openTime) == 59)
        #expect(shown.slot(ofOpenTime: list[79].openTime) == nil)
        #expect(shown.slot(ofOpenTime: 1) == nil)
    }

    @Test("这一屏画的是哪一段：第一根到最后一根的开盘时间，翻动之后跟着变；没有 K 线是 nil")
    func span() {
        let list = candles(0, 139)
        #expect(frame(list).span == list[80].openTime...list[139].openTime)
        #expect(frame(list, offset: 20).span == list[60].openTime...list[122].openTime)
        #expect(frame([]).span == nil)
    }

    // MARK: 均线

    @Test("三条均线的点按 EMA(5)、EMA(15)、EMA(30) 的顺序给，落在对应 K 线的格子上")
    func averagesFollowTheBars() {
        let list = candles(0, 139)
        let shown = frame(list)
        let closes = list.map(\.close)
        for (index, line) in BinanceEMALine.allCases.enumerated() {
            let series = BinanceEMA.series(closes, period: line.period)
            let dots = shown.averages[index]
            #expect(dots.count == 60, "\(line.name)")
            #expect(dots.map(\.slot) == Array(0..<60), "\(line.name)")
            #expect(dots.first?.value == series[80], "\(line.name)")
            #expect(dots.last?.value == series[139], "\(line.name)")
        }
    }

    @Test("K 线不够一个周期的那几根没有这条均线：只留有值的点")
    func averagesStartLate() {
        let shown = frame(candles(0, 9))
        #expect(shown.averages[0].map(\.slot) == Array(4..<10))
        #expect(shown.averages[1].isEmpty)
        #expect(shown.averages[2].isEmpty)
    }

    // MARK: 纵轴

    @Test("纵轴是这一屏里最低价到最高价，上下各留 8% 的空")
    func yDomain() {
        let list = [candle(0, close: 100), candle(1, close: 110), candle(2, close: 105)]
        let shown = frame(list)
        // 最低 99、最高 111，差 12，留 0.96。
        #expect(abs(shown.yDomain.lowerBound - 98.04) < 1e-9)
        #expect(abs(shown.yDomain.upperBound - 111.96) < 1e-9)
    }

    @Test("只看这一屏：翻到别处，屏外的极值不再撑大纵轴")
    func yDomainOnlyCountsWhatIsShown() {
        var list = (0..<140).map { candle($0, close: 600) }
        list[10] = candle(10, close: 900)
        let latest = frame(list)
        #expect(latest.yDomain.upperBound < 700)
        let early = frame(list, offset: 80)
        #expect(early.yDomain.upperBound > 900)
    }

    @Test("价格一动不动：按价格的千分之二留空，纵轴不缩成一个点")
    func flatPrice() {
        let shown = frame([flat(100), flat(100, at: 1)])
        #expect(abs(shown.yDomain.lowerBound - 99.8) < 1e-9)
        #expect(abs(shown.yDomain.upperBound - 100.2) < 1e-9)
    }

    @Test("价格接近零又一动不动：至少留 0.01，不缩成一个点")
    func flatNearZero() {
        let shown = frame([flat(0.5)])
        #expect(abs(shown.yDomain.lowerBound - 0.49) < 1e-9)
        #expect(abs(shown.yDomain.upperBound - 0.51) < 1e-9)
    }

    @Test("价格只动了不到 1 块：照样按差价的 8% 留空，不当成一动不动")
    func smallSpan() {
        let list = [
            BinanceCandle(
                openTime: klineStart, open: 100, high: 100.5, low: 100, close: 100.5, volume: 1, quoteVolume: 1)
        ]
        let shown = frame(list)
        #expect(abs(shown.yDomain.lowerBound - 99.96) < 1e-9)
        #expect(abs(shown.yDomain.upperBound - 100.54) < 1e-9)
    }

    @Test("均线跑到 K 线之外时也要在纵轴里：不能让线画出图外")
    func yDomainIncludesTheAverages() {
        let list = [flat(100), flat(100, at: 1), flat(100, at: 2)]
        let shown = BinanceKlineFrame(
            candles: list, averages: [[nil, nil, 120], [90, 90, 90], []], offset: 0, interval: .minutes3)
        // 最低 90（中线）、最高 120（快线），差 30，留 2.4。
        #expect(abs(shown.yDomain.lowerBound - 87.6) < 1e-9)
        #expect(abs(shown.yDomain.upperBound - 122.4) < 1e-9)
    }

    // MARK: 实体

    @Test("图高 280 点：与界面里图的高度是同一个数，平盘实体的最小高度按它换算")
    func plotHeight() {
        #expect(BinanceKlineFrame.plotPoints == 280)
    }

    @Test("涨跌分明的 K 线：实体就是开盘与收盘之间，不管涨跌")
    func bodyBetweenOpenAndClose() {
        let rising = BinanceCandle(
            openTime: klineStart, open: 100, high: 110, low: 95, close: 105, volume: 1, quoteVolume: 1)
        let falling = BinanceCandle(
            openTime: klineStart + klineStep, open: 105, high: 108, low: 98, close: 100, volume: 1, quoteVolume: 1)
        let shown = frame([rising, falling])
        #expect(shown.bars[0].bodyLow == 100)
        #expect(shown.bars[0].bodyHigh == 105)
        #expect(shown.bars[1].bodyLow == 100)
        #expect(shown.bars[1].bodyHigh == 105)
    }

    @Test("开盘等于收盘的平盘：实体至少有 1 点高，画出来不会什么都看不见，且仍以收盘价为中心")
    func dojiHasAMinimumBody() {
        let doji = BinanceCandle(
            openTime: klineStart, open: 100, high: 110, low: 90, close: 100, volume: 1, quoteVolume: 1)
        let shown = frame([doji])
        let span = shown.yDomain.upperBound - shown.yDomain.lowerBound
        let body = shown.bars[0]
        #expect(abs((body.bodyHigh - body.bodyLow) - span / BinanceKlineFrame.plotPoints) < 1e-9)
        #expect(abs((body.bodyHigh + body.bodyLow) / 2 - 100) < 1e-9)
    }

    @Test("实体几乎是平的（开盘与收盘只差几分）也加厚到 1 点高，以两者的中点为中心")
    func nearDojiIsThickenedAroundItsMiddle() {
        let near = BinanceCandle(
            openTime: klineStart, open: 100, high: 110, low: 90, close: 100.04, volume: 1, quoteVolume: 1)
        let shown = frame([near])
        let span = shown.yDomain.upperBound - shown.yDomain.lowerBound
        let body = shown.bars[0]
        #expect(abs((body.bodyHigh - body.bodyLow) - span / BinanceKlineFrame.plotPoints) < 1e-9)
        #expect(abs((body.bodyHigh + body.bodyLow) / 2 - 100.02) < 1e-9)
    }

    @Test("实体比 1 点高的不加宽")
    func tallBodyIsUntouched() {
        let shown = frame([candle(0, close: 600)])
        let bar = shown.bars[0]
        #expect(bar.bodyLow == 599.75)
        #expect(bar.bodyHigh == 600)
    }

    @Test("横轴的字随周期换写法")
    func labelsFollowTheInterval() {
        let list = [candle(0)]
        #expect(frame(list, interval: .minutes3).labels.first == "08:00")
        #expect(frame(list, interval: .minutes15).labels.first == "08:00")
        #expect(frame(list, interval: .hours4).labels.first == "11-24 08:00")
        #expect(frame(list, interval: .day1).labels.first == "11-24")
    }
}
