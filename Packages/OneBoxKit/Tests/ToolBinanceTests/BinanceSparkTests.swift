import Foundation
import Testing

@testable import ToolBinance

/// 交易对卡片上的小折线图口径与 Web 的 `sparkline.ts` 一致：最近 144 个 5 分钟收盘价，
/// 最新价叠在最后一个点上，基准价是由最新价与 24 小时涨跌幅反推出来的 24 小时前价格。
struct BinanceSparkTests {
    @Test func constantsMatchTheCardChart() {
        #expect(BinanceSpark.pointCount == 144)
        #expect(BinanceSpark.interval == .minutes5)
    }

    @Test func closesKeepsOnlyTheLast144Closes() {
        let list = (0..<320).map { candle($0, close: Double($0)) }
        let closes = BinanceSpark.closes(list)
        #expect(closes.count == 144)
        #expect(closes.first == 176)
        #expect(closes.last == 319)
    }

    @Test func pointsOverlayTheLivePriceOnTheLastPoint() {
        let closes = [1.0, 2.0, 3.0]
        #expect(BinanceSpark.points(closes: closes, last: 4) == [1, 2, 4])
        #expect(closes == [1, 2, 3])

        let long = (0..<320).map { Double($0) }
        #expect(BinanceSpark.points(closes: long, last: nil) == Array(long.suffix(144)))
        #expect(BinanceSpark.points(closes: [1, 2, 3], last: .nan) == [1, 2, 3])
        #expect(BinanceSpark.points(closes: [], last: 5).isEmpty)
    }

    @Test func baselineIsThePrice24HoursAgo() throws {
        let up = try #require(BinanceSpark.baseline(last: 505, changePct: 1.36))
        #expect(abs(up - 505 / 1.0136) < 1e-9)
        let down = try #require(BinanceSpark.baseline(last: 8.42, changePct: -2.21))
        #expect(abs(down - 8.42 / 0.9779) < 1e-9)

        #expect(BinanceSpark.baseline(last: nil, changePct: 1) == nil)
        #expect(BinanceSpark.baseline(last: 100, changePct: nil) == nil)
        #expect(BinanceSpark.baseline(last: 100, changePct: .nan) == nil)
        #expect(BinanceSpark.baseline(last: 100, changePct: -100) == nil)
        #expect(BinanceSpark.baseline(last: 100, changePct: -120) == nil)
    }

    @Test func geometryMapsIntoNormalizedBoxAndIncludesTheBaseline() throws {
        let rising = try #require(BinanceSparkGeometry.make(points: [100, 110, 105], baseline: 90))
        #expect(rising.points.first?.x == 0)
        #expect(rising.points.last?.x == 1)
        #expect(rising.points.allSatisfy { $0.y >= 0 && $0.y <= 1 })
        let risingBaseline = try #require(rising.baselineY)
        let risingLast = try #require(rising.points.last)
        #expect(risingBaseline > risingLast.y)

        let falling = try #require(BinanceSparkGeometry.make(points: [110, 100, 105], baseline: 120))
        let fallingBaseline = try #require(falling.baselineY)
        let fallingLast = try #require(falling.points.last)
        #expect(fallingBaseline < fallingLast.y)

        let noBaseline = try #require(BinanceSparkGeometry.make(points: [1, 2], baseline: nil))
        #expect(noBaseline.baselineY == nil)
    }

    @Test func flatSeriesKeepsFinitePoints() throws {
        let flat = try #require(BinanceSparkGeometry.make(points: [10, 10, 10], baseline: nil))
        #expect(flat.points.allSatisfy { $0.y.isFinite && $0.y >= 0 && $0.y <= 1 })
    }

    @Test func geometryNeedsAtLeastTwoFinitePoints() {
        #expect(BinanceSparkGeometry.make(points: [], baseline: 1) == nil)
        #expect(BinanceSparkGeometry.make(points: [10], baseline: 10) == nil)
        #expect(BinanceSparkGeometry.make(points: [10, .nan], baseline: 10) == nil)
    }

    @Test func usesSessionChartOnlyWhileTheUnderlyingMarketIsInASession() {
        for type in ["PRE_MARKET", "REGULAR", "AFTER_MARKET", "OVERNIGHT"] {
            #expect(BinanceSpark.usesSessionChart(BinanceMarketSession(type: type, startTime: 1, endTime: 2)))
        }
        for type in ["PRE_OPEN", "LUNCH_BREAK", "CLOSING_AUCTION", "AFTER_CLOSE", "NO_TRADING"] {
            #expect(!BinanceSpark.usesSessionChart(BinanceMarketSession(type: type, startTime: 1, endTime: 2)))
        }
        #expect(!BinanceSpark.usesSessionChart(nil))
    }

    private func sessionCandle(_ time: Int64, open: Double, close: Double) -> BinanceCandle {
        BinanceCandle(
            openTime: time, open: open, high: max(open, close), low: min(open, close), close: close, volume: 1,
            quoteVolume: 1)
    }

    private var regularSession: BinanceMarketSession {
        BinanceMarketSession(type: "REGULAR", startTime: 1_000, endTime: 11_000)
    }

    @Test func sessionBaseKeepsOnlyTheSessionAndUsesItsFirstOpenAsBaseline() {
        let list = [
            sessionCandle(500, open: 90, close: 90),
            sessionCandle(1_000, open: 100, close: 100.5),
            sessionCandle(6_000, open: 101, close: 101.5),
            sessionCandle(11_000, open: 102, close: 102),
        ]
        let base = BinanceSpark.sessionBase(candles: list, session: regularSession)
        #expect(base.key == "REGULAR:1000:11000")
        #expect(base.points == [.init(time: 1_000, value: 100.5), .init(time: 6_000, value: 101.5)])
        #expect(base.baseline == 100)
    }

    @Test func sessionSeriesPlacesTheLivePriceAtTheCurrentProgressAndClampsWhenClosed() {
        let base = BinanceSpark.SessionBase(
            key: "REGULAR:1000:11000",
            points: [.init(time: 1_000, value: 100), .init(time: 6_000, value: 101)],
            baseline: 100)
        let live = BinanceSpark.sessionSeries(base: base, last: 102, now: 8_000, session: regularSession)
        #expect(
            live.points == [
                .init(time: 1_000, value: 100), .init(time: 6_000, value: 101), .init(time: 8_000, value: 102),
            ])
        #expect(live.baseline == 100)
        #expect(live.change == 2)

        let closed = BinanceSpark.sessionSeries(base: base, last: 99, now: 20_000, session: regularSession)
        #expect(closed.points.last == .init(time: 11_000, value: 99))
        #expect(closed.change == -1)
    }

    @Test func sessionGeometryPositionsPointsByTimeInsideTheSession() throws {
        let points = [
            BinanceSpark.TimedPoint(time: 1_000, value: 100),
            BinanceSpark.TimedPoint(time: 3_000, value: 102),
            BinanceSpark.TimedPoint(time: 6_000, value: 101),
        ]
        let geometry = try #require(
            BinanceSparkGeometry.make(sessionPoints: points, baseline: 100, session: regularSession))
        #expect(geometry.points.map(\.x) == [0, 0.2, 0.5])
        #expect(geometry.points.allSatisfy { $0.y >= 0 && $0.y <= 1 })
        #expect(geometry.baselineY != nil)

        let full = try #require(
            BinanceSparkGeometry.make(
                sessionPoints: [.init(time: 1_000, value: 100), .init(time: 11_000, value: 103)],
                baseline: 100, session: regularSession))
        #expect(full.points.map(\.x) == [0, 1])
    }

    @Test func sessionGeometryRejectsAnEmptyWindowOrTooFewPoints() {
        let points = [BinanceSpark.TimedPoint(time: 1_000, value: 100), .init(time: 2_000, value: 101)]
        let emptyWindow = BinanceMarketSession(type: "REGULAR", startTime: 1_000, endTime: 1_000)
        #expect(BinanceSparkGeometry.make(sessionPoints: points, baseline: 100, session: emptyWindow) == nil)
        #expect(
            BinanceSparkGeometry.make(
                sessionPoints: [points[0]], baseline: 100, session: regularSession) == nil)
    }
}
