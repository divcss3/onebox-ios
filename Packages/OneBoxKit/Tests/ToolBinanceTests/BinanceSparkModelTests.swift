import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// ScriptedSparkAPI 按交易对回答 5 分钟 K 线，记下每次问的是哪个交易对、周期与起点；可以让请求停在半路。
@MainActor
final class ScriptedSparkAPI: BinanceKlineAPI {
    struct Call: Equatable {
        let symbol: String
        let interval: BinanceKlineInterval
        let from: Int64?
    }

    var answers: [String: Result<[BinanceCandle], ApiError>] = [:]
    var queuedAnswers: [Result<[BinanceCandle], ApiError>] = []
    private(set) var calls: [Call] = []
    private(set) var completed = 0
    let hold = Hold()

    func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
        calls.append(Call(symbol: symbol, interval: interval, from: from))
        let result = queuedAnswers.isEmpty ? (answers[symbol] ?? .success([])) : queuedAnswers.removeFirst()
        await hold.wait()
        completed += 1
        return BinanceKlines(interval: interval.rawValue, candles: try result.get())
    }
}

/// 卡片小图的取数：按交易对读 5 分钟 K 线，页面看得见时每 60 秒刷新一次；
/// 最新价由卡片的 2 秒状态轮询叠上去，所以这里不更频繁地读；读不到保留上一次。
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct BinanceSparkModelTests {
    private func make(_ api: ScriptedSparkAPI, clock: ManualClock = ManualClock()) -> BinanceSparkModel {
        BinanceSparkModel(api: api, clock: clock)
    }

    private func series(count: Int, start: Double = 0) -> [BinanceCandle] {
        (0..<count).map { candle($0, close: start + Double($0)) }
    }

    @Test func refreshIntervalAndPointCountMatchTheCard() {
        #expect(BinanceSparkModel.refreshInterval == .seconds(60))
        #expect(BinanceSparkModel.pointCount == 144)
    }

    @Test func readsTheLast144ClosesForEachSymbol() async {
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 320, start: 100))
        api.answers["BTCUSDT"] = .success(series(count: 10, start: 900))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()

        #expect(api.calls.map(\.symbol) == ["QQQUSDT", "BTCUSDT"])
        #expect(api.calls.allSatisfy { $0.interval == .minutes5 && $0.from == nil })
        #expect(model.closes["QQQUSDT"]?.count == 144)
        #expect(model.closes["QQQUSDT"]?.first == 276)
        #expect(model.closes["QQQUSDT"]?.last == 419)
        #expect(model.closes["BTCUSDT"] == (900..<910).map { Double($0) })
    }

    @Test func readsEveryMinuteAndStopsWhileThePageIsInactive() async {
        let clock = ManualClock()
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 144))
        let model = make(api, clock: clock)
        model.setSymbols(["QQQUSDT"])
        model.start()
        #expect(await eventually { api.calls.count == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(59))
        #expect(api.calls.count == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls.count == 2 })

        model.pause()
        #expect(await eventually { clock.sleeperCount == 0 })
        await clock.advance(by: .seconds(120))
        #expect(api.calls.count == 2)

        model.resume()
        #expect(await eventually { api.calls.count == 3 })
        model.stop()
    }

    @Test func aNewSymbolIsReadWithoutWaitingForTheNextMinute() async {
        let clock = ManualClock()
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 144, start: 100))
        api.answers["BTCUSDT"] = .success(series(count: 144, start: 900))
        let model = make(api, clock: clock)
        model.setSymbols(["QQQUSDT"])
        model.start()
        #expect(await eventually { api.calls.count == 1 })
        #expect(await clock.waitForSleepers(1))

        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        #expect(await eventually { api.calls.contains { $0.symbol == "BTCUSDT" } })
        #expect(await eventually { model.closes["BTCUSDT"] != nil })

        model.setSymbols(["QQQUSDT"])
        #expect(model.closes["BTCUSDT"] == nil)
        #expect(model.closes["QQQUSDT"] != nil)
        model.stop()
    }

    @Test func failureKeepsThePreviousSeriesAndOtherSymbolsStillLoad() async {
        let api = ScriptedSparkAPI()
        let first = series(count: 144, start: 100)
        api.answers["QQQUSDT"] = .success(first)
        api.answers["BTCUSDT"] = .failure(ApiError(status: 502, message: "读不到 K 线"))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()
        #expect(model.closes["QQQUSDT"]?.count == 144)
        #expect(model.closes["BTCUSDT"] == nil)

        api.answers["QQQUSDT"] = .failure(ApiError(status: 502, message: "读不到 K 线"))
        api.answers["BTCUSDT"] = .success(series(count: 144, start: 900))
        await model.refresh()
        #expect(model.closes["QQQUSDT"] == first.map(\.close))
        #expect(model.closes["BTCUSDT"]?.count == 144)
    }

    @Test func removingAPairPrunesItsSeries() async {
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 144))
        api.answers["BTCUSDT"] = .success(series(count: 144))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()
        model.setSymbols(["QQQUSDT"])
        #expect(model.closes["BTCUSDT"] == nil)
        #expect(model.closes["QQQUSDT"] != nil)
    }

    private func sessionCandles(count: Int, session: BinanceMarketSession, start: Double) -> [BinanceCandle] {
        (0..<count).map { index in
            let close = start + Double(index)
            return BinanceCandle(
                openTime: session.startTime + Int64(index) * 300_000,
                open: close - 0.5, high: close + 1, low: close - 1, close: close, volume: 1, quoteVolume: 1)
        }
    }

    @Test func readsAUsEquitySessionFromItsStart() async {
        let api = ScriptedSparkAPI()
        let session = BinanceMarketSession(type: "REGULAR", startTime: 1_000_000, endTime: 3_340_000)
        api.answers["QQQUSDT"] = .success(sessionCandles(count: 3, session: session, start: 100))
        let model = make(api)
        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": session])
        await model.refresh()

        #expect(api.calls.first?.from == session.startTime)
        #expect(model.closes["QQQUSDT"] == nil)
        #expect(model.sessionSeries["QQQUSDT"]?.key == BinanceSpark.sessionKey(session))
        #expect(model.sessionSeries["QQQUSDT"]?.baseline == 99.5)
        #expect(model.sessionSeries["QQQUSDT"]?.points.map(\.value) == [100, 101, 102])
    }

    @Test func readsTheRolling12HourChartWhenTheUnderlyingMarketIsClosed() async {
        let api = ScriptedSparkAPI()
        let closed = BinanceMarketSession(type: "NO_TRADING", startTime: 1_000_000, endTime: 4_780_000)
        api.answers["QQQUSDT"] = .success(series(count: 320, start: 100))
        let model = make(api)
        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": closed])
        await model.refresh()

        #expect(api.calls.map(\.from) == [nil])
        #expect(model.closes["QQQUSDT"]?.count == 144)
        #expect(model.closes["QQQUSDT"]?.first == 276)
        #expect(model.sessionSeries["QQQUSDT"] == nil)
    }

    @Test func readsTheRollingChartDuringAnAShareLunchBreak() async {
        let api = ScriptedSparkAPI()
        let lunch = BinanceMarketSession(type: "LUNCH_BREAK", startTime: 3_340_000, endTime: 4_480_000)
        api.answers["CXMTUSDT"] = .success(series(count: 320, start: 100))
        let model = make(api)
        model.setSymbols(["CXMTUSDT"], sessions: ["CXMTUSDT": lunch])
        await model.refresh()

        #expect(api.calls.map(\.from) == [nil])
        #expect(model.closes["CXMTUSDT"]?.count == 144)
        #expect(model.sessionSeries["CXMTUSDT"] == nil)
    }

    @Test func closingTheUnderlyingMarketClearsTheSessionCurveAndDropsTheLateAnswer() async {
        let clock = ManualClock()
        let api = ScriptedSparkAPI()
        let regular = BinanceMarketSession(type: "REGULAR", startTime: 1_000_000, endTime: 3_340_000)
        let closed = BinanceMarketSession(type: "NO_TRADING", startTime: 1_000_000, endTime: 3_340_000)
        api.queuedAnswers = [
            .success(sessionCandles(count: 3, session: regular, start: 100)),
            .success(series(count: 3, start: 300)),
        ]
        api.hold.isOn = true
        let model = make(api, clock: clock)
        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": regular])
        model.start()
        #expect(await eventually { api.calls.count == 1 && api.hold.count == 1 })

        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": closed])
        #expect(model.sessionSeries["QQQUSDT"] == nil)
        #expect(await eventually { api.calls.count == 2 && api.hold.count == 2 })
        #expect(api.calls.map(\.from) == [regular.startTime, nil])

        api.hold.releaseFirst()
        #expect(await eventually { api.completed == 1 })
        await Task.yield()
        #expect(model.sessionSeries["QQQUSDT"] == nil)
        #expect(model.closes["QQQUSDT"] == nil)

        api.hold.releaseFirst()
        #expect(await eventually { model.closes["QQQUSDT"] == [300, 301, 302] })
        #expect(model.sessionSeries["QQQUSDT"] == nil)
        model.stop()
    }

    @Test func switchingSessionsClearsTheOldCurveAndDropsTheLateAnswer() async {
        let clock = ManualClock()
        let api = ScriptedSparkAPI()
        let regular = BinanceMarketSession(type: "REGULAR", startTime: 1_000_000, endTime: 3_340_000)
        let after = BinanceMarketSession(type: "AFTER_MARKET", startTime: 3_340_000, endTime: 4_780_000)
        api.queuedAnswers = [
            .success(sessionCandles(count: 3, session: regular, start: 100)),
            .success(sessionCandles(count: 3, session: after, start: 200)),
        ]
        api.hold.isOn = true
        let model = make(api, clock: clock)
        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": regular])
        model.start()
        #expect(await eventually { api.calls.count == 1 && api.hold.count == 1 })

        model.setSymbols(["QQQUSDT"], sessions: ["QQQUSDT": after])
        #expect(model.sessionSeries["QQQUSDT"] == nil)
        #expect(await eventually { api.calls.count == 2 && api.hold.count == 2 })
        #expect(api.calls.map(\.from) == [regular.startTime, after.startTime])

        api.hold.releaseFirst()
        #expect(await eventually { api.completed == 1 })
        await Task.yield()
        #expect(model.sessionSeries["QQQUSDT"] == nil)

        api.hold.releaseFirst()
        #expect(await eventually { model.sessionSeries["QQQUSDT"]?.key == BinanceSpark.sessionKey(after) })
        #expect(model.sessionSeries["QQQUSDT"]?.points.map(\.value) == [200, 201, 202])
        model.stop()
    }
}
