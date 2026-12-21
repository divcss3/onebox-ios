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
    private(set) var calls: [Call] = []
    let hold = Hold()

    func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
        calls.append(Call(symbol: symbol, interval: interval, from: from))
        let result = answers[symbol] ?? .success([])
        await hold.wait()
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
        #expect(BinanceSparkModel.pointCount == 288)
    }

    @Test func readsTheLast288ClosesForEachSymbol() async {
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 320, start: 100))
        api.answers["BTCUSDT"] = .success(series(count: 10, start: 900))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()

        #expect(api.calls.map(\.symbol) == ["QQQUSDT", "BTCUSDT"])
        #expect(api.calls.allSatisfy { $0.interval == .minutes5 && $0.from == nil })
        #expect(model.closes["QQQUSDT"]?.count == 288)
        #expect(model.closes["QQQUSDT"]?.first == 132)
        #expect(model.closes["QQQUSDT"]?.last == 419)
        #expect(model.closes["BTCUSDT"] == (900..<910).map { Double($0) })
    }

    @Test func readsEveryMinuteAndStopsWhileThePageIsInactive() async {
        let clock = ManualClock()
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 288))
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
        api.answers["QQQUSDT"] = .success(series(count: 288, start: 100))
        api.answers["BTCUSDT"] = .success(series(count: 288, start: 900))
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
        let first = series(count: 288, start: 100)
        api.answers["QQQUSDT"] = .success(first)
        api.answers["BTCUSDT"] = .failure(ApiError(status: 502, message: "读不到 K 线"))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()
        #expect(model.closes["QQQUSDT"]?.count == 288)
        #expect(model.closes["BTCUSDT"] == nil)

        api.answers["QQQUSDT"] = .failure(ApiError(status: 502, message: "读不到 K 线"))
        api.answers["BTCUSDT"] = .success(series(count: 288, start: 900))
        await model.refresh()
        #expect(model.closes["QQQUSDT"] == first.map(\.close))
        #expect(model.closes["BTCUSDT"]?.count == 288)
    }

    @Test func removingAPairPrunesItsSeries() async {
        let api = ScriptedSparkAPI()
        api.answers["QQQUSDT"] = .success(series(count: 288))
        api.answers["BTCUSDT"] = .success(series(count: 288))
        let model = make(api)
        model.setSymbols(["QQQUSDT", "BTCUSDT"])
        await model.refresh()
        model.setSymbols(["QQQUSDT"])
        #expect(model.closes["BTCUSDT"] == nil)
        #expect(model.closes["QQQUSDT"] != nil)
    }
}
