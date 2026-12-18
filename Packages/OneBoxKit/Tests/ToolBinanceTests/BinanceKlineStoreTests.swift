import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// K 线缓存的合并规则对齐 Web 的 `klines.test.ts`：第一次读整段，之后只补最新的几根；最后一根往往还没收盘，新版本换掉旧的；
/// 接不上就整段重读；空回答与失败都不能擦掉已有的图；每个周期最多留 600 根。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BinanceKlineStoreTests {
    private let store = BinanceKlineStore()
    private let api = ScriptedKlineAPI()

    private func load(_ interval: BinanceKlineInterval = .minutes3) async throws -> [BinanceCandle] {
        try await store.load(symbol: "BTCUSDT", interval, using: api)
    }

    @Test("换合约后不再用上一份合约留在内存里的 K 线")
    func switchingSymbolClearsTheCache() async throws {
        api.answer(candles(0, 5))
        _ = try await store.load(symbol: "QQQUSDT", .minutes3, using: api)
        api.answer((0...5).map { candle($0, close: 96_500 + Double($0)) })
        let btc = try await store.load(symbol: "BTCUSDT", .minutes3, using: api)
        #expect(btc.last?.close == 96_505)
        #expect(store.candles(for: .minutes3).last?.close == 96_505)
    }

    @Test("第一次读整段，并留在内存里")
    func readsTheWholeSeriesTheFirstTime() async throws {
        api.answer(candles(0, 299))

        let all = try await load()

        #expect(api.calls == [.init(interval: .minutes3, from: nil)])
        #expect(all.count == 300)
        #expect(store.candles(for: .minutes3) == all)
    }

    @Test("之后只要最新的：从内存里最后一根的开盘时间起")
    func asksOnlyForTheLatestAfterThat() async throws {
        api.answer(candles(0, 299))
        _ = try await load()
        api.answer([candle(299), candle(300)])

        let all = try await load()

        #expect(api.calls.last == .init(interval: .minutes3, from: candle(299).openTime))
        #expect(all.count == 301)
        #expect(all.last == candle(300))
    }

    // 最后一根往往还没收盘：这次读到的是它新的开高低收，要换掉内存里旧的，而不是留着旧的再加一根。
    @Test("最后一根还在走：新版本换掉旧的，不是再加一根")
    func replacesTheFormingCandle() async throws {
        api.answer(candles(0, 9))
        _ = try await load()
        api.answer([candle(9, close: 700)])

        let all = try await load()

        #expect(all.count == 10)
        #expect(all.last?.close == 700)
    }

    @Test("回来的第一根不是内存里最后一根（中间漏了一段）就整段重读：图上不能有断层")
    func readsEverythingAgainWhenTheAnswerDoesNotJoin() async throws {
        api.answer(candles(0, 9))
        _ = try await load()
        // 页面睡了很久：回来的第一根不是内存里最后一根，中间漏了一大段。
        api.answer(candles(40, 49))
        api.answer(candles(20, 49))

        let all = try await load()

        #expect(api.calls.count == 3)
        #expect(api.calls.last == .init(interval: .minutes3, from: nil))
        #expect(all == candles(20, 49))
        #expect(store.candles(for: .minutes3) == candles(20, 49))
    }

    @Test("回答是空的就保留已有的，不擦掉图")
    func keepsWhatItHasWhenTheAnswerIsEmpty() async throws {
        api.answer(candles(0, 9))
        _ = try await load()
        api.answer([])

        #expect(try await load() == candles(0, 9))
    }

    @Test("第一次的回答就是空的：下一次仍然整段读")
    func readsEverythingAgainWhenTheFirstAnswerWasEmpty() async throws {
        api.answer([])
        #expect(try await load().isEmpty)
        api.answer(candles(0, 4))

        _ = try await load()

        #expect(api.calls.last == .init(interval: .minutes3, from: nil))
    }

    @Test("最多留 600 根，丢掉最老的")
    func keepsNoMoreThanItShould() async throws {
        let most = BinanceKlineStore.maxKept
        #expect(most == 600)
        api.answer(candles(0, most - 1))
        _ = try await load()
        api.answer([candle(most - 1), candle(most), candle(most + 1)])

        let all = try await load()

        #expect(all.count == most)
        #expect(all.first == candle(2))
        #expect(all.last == candle(most + 1))
    }

    @Test("第一次读到的比 600 根多：也只留最新的 600 根")
    func capsTheFirstReadToo() async throws {
        api.answer(candles(0, 699))

        let all = try await load()

        #expect(all.count == 600)
        #expect(all.first == candle(100))
    }

    @Test("每个周期各留各的")
    func keepsEveryIntervalApart() async throws {
        api.answer(candles(0, 9))
        _ = try await load(.minutes3)
        api.answer(candles(0, 4), interval: "15m")

        _ = try await load(.minutes15)

        #expect(api.calls.last == .init(interval: .minutes15, from: nil))
        #expect(store.candles(for: .minutes3).count == 10)
        #expect(store.candles(for: .minutes15).count == 5)
    }

    @Test("读失败时内存原样不动，下次从那里接着读")
    func leavesMemoryAsItWasWhenAReadFails() async throws {
        api.answer(candles(0, 9))
        _ = try await load()
        api.fail(ApiError(status: 502, message: "云服务暂时没有回应"))

        do {
            _ = try await load()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.message == "云服务暂时没有回应")
        }

        #expect(store.candles(for: .minutes3) == candles(0, 9))
        api.answer([candle(9), candle(10)])
        #expect(try await load().count == 11)
        #expect(api.calls.last == .init(interval: .minutes3, from: candle(9).openTime))
    }

    // 手动刷新、或切换周期来回点，可能同时有两次读取在路上；先发的回应晚到时，不能把更新的数据盖回去。
    @Test("先发的回应晚到：不能把更新的数据盖回去")
    func doesNotLetAnOlderAnswerRollNewerCandlesBack() async throws {
        api.answer(candles(0, 9))
        _ = try await load()
        // 第 2 次请求（慢的那个）停在半路，第 3 次先回来。
        let slow = api.hold(call: 2)
        api.answer([candle(9), candle(10)])
        api.answer([candle(9), candle(10), candle(11)])

        let older = Task { try await load() }
        #expect(await eventually { api.calls.count == 2 })
        let newer = try await load()
        #expect(newer.last == candle(11))
        slow.release()
        let late = try await older.value

        #expect(late.last == candle(11))
        #expect(store.candles(for: .minutes3).last == candle(11))
    }

    @Test("交出去的数组不会被之后的合并改动")
    func neverChangesAnArrayItHandedOut() async throws {
        api.answer(candles(0, 4))
        let first = try await load()
        api.answer([candle(4, close: 999), candle(5)])

        _ = try await load()

        #expect(first == candles(0, 4))
    }

    @Test("没读过的周期是空的")
    func emptyForAnIntervalNeverRead() {
        #expect(store.candles(for: .hours4).isEmpty)
    }
}
