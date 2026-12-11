import Testing

@testable import ToolBinance

/// 这个文件守的是页面画的均线与服务器判断金叉死叉用的是同一条：算例与 Web 的 `ema.test.ts`、后端的 `ema_test.go` 是同一批。
struct BinanceEMATests {
    @Test("第一个值是前 period 根的简单平均，之后每根的权重是 2 / (period + 1)")
    func startsFromThePlainAverage() {
        // 第一个值是 (1 + 2 + 3) / 3 = 2；之后 k = 0.5：4 × 0.5 + 2 × 0.5 = 3，5 × 0.5 + 3 × 0.5 = 4。
        #expect(BinanceEMA.series([1, 2, 3, 4, 5], period: 3) == [nil, nil, 2, 3, 4])
    }

    @Test("没看够一个 period 之前没有值")
    func noValueUntilAWholePeriod() {
        #expect(BinanceEMA.series([1, 2], period: 5) == [nil, nil])
        #expect(BinanceEMA.series([], period: 5) == [])
    }

    @Test("刚好看够一个 period：只有最后一根有值，就是这几根的简单平均")
    func exactlyOnePeriod() {
        #expect(BinanceEMA.series([1, 2, 3], period: 3) == [nil, nil, 2])
    }

    @Test("period 是 1 时就是收盘价本身")
    func periodOneIsTheClose() {
        #expect(BinanceEMA.series([3, 1, 4, 1, 5], period: 1) == [3, 1, 4, 1, 5])
    }

    @Test("period 不是正整数时全是 nil：宁可不画，也不画出没有意义的线")
    func refusesANonPositivePeriod() {
        #expect(BinanceEMA.series([1, 2, 3], period: 0) == [nil, nil, nil])
        #expect(BinanceEMA.series([1, 2, 3], period: -2) == [nil, nil, nil])
    }

    // 技术分析教科书里常见的 10 日 EMA 算例（StockCharts）：第一个值 22.22，随后逐日是下面这些。
    // 教科书每一步都四舍五入到分，累积下来个别天会差 0.01，所以逐日只要求差在一分以内。
    @Test("与教科书的 10 日算例相符，每天差在一分以内")
    func agreesWithTheTextbookExample() throws {
        let closes: [Double] = [
            22.27, 22.19, 22.08, 22.17, 22.18, 22.13, 22.23, 22.43, 22.24, 22.29,
            22.15, 22.39, 22.38, 22.61, 23.36, 24.05, 23.75, 23.83, 23.95, 23.63,
            23.82, 23.87, 23.65, 23.19, 23.1, 23.33, 22.68, 23.1, 22.4, 22.17,
        ]
        let expected: [Double] = [
            22.22, 22.21, 22.24, 22.27, 22.33, 22.52, 22.8, 22.97, 23.13, 23.28,
            23.34, 23.43, 23.51, 23.54, 23.47, 23.4, 23.39, 23.26, 23.23, 23.08,
            22.92,
        ]

        let values = BinanceEMA.series(closes, period: 10)

        #expect(values.prefix(9).allSatisfy { $0 == nil })
        let rest = Array(values.dropFirst(9))
        #expect(rest.count == expected.count)
        for (day, want) in expected.enumerated() {
            let value = try #require(rest[day])
            #expect(abs(value - want) <= 0.011, "第 \(day) 天是 \(value)，教科书是 \(want)")
        }
        // 第一个值是前十天的简单平均。
        #expect(abs(try #require(rest[0]) - 22.22) <= 0.005)
    }

    @Test("值的个数与收盘价一样多，才能和 K 线逐根对上")
    func asManyValuesAsCloses() {
        let closes = (0..<300).map { 600 + Double($0) }
        #expect(BinanceEMA.series(closes, period: 30).count == 300)
    }

    @Test("三条线由快到慢是 5、15、30，粗细 1.5、0.75、1.5：5 与 30 是金叉死叉用的两条")
    func theThreeLines() {
        #expect(BinanceEMALine.allCases == [.fast, .mid, .slow])
        #expect(BinanceEMALine.allCases.map(\.period) == [5, 15, 30])
        #expect(BinanceEMALine.allCases.map(\.width) == [1.5, 0.75, 1.5])
        #expect(BinanceEMALine.allCases.map(\.name) == ["EMA(5)", "EMA(15)", "EMA(30)"])
    }
}
