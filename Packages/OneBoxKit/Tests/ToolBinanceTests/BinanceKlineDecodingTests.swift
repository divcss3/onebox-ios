import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

/// 夹具 JSON 的形状抄自后端的 `klines.go`、`cross.go` 与 Web 的 `types.ts`；这里证明每个字段都落到对应的属性上。
struct BinanceKlineDecodingTests {
    private struct Envelope<Value: Decodable>: Decodable { let data: Value }

    private func klines(_ file: String) throws -> BinanceKlines {
        try Fixture.decode(Envelope<BinanceKlines>.self, from: "binance/\(file)").data
    }

    @Test("QQQ 的 15 分钟夹具最后一根收在 505")
    func decodesTheQqqFifteenMinuteSeries() throws {
        let reply = try klines("klines-qqq-15m.json")
        #expect(reply.candles.last?.close == 505)
    }

    @Test("15 分钟夹具：周期名、140 根、最后一根的每个字段")
    func decodesTheFifteenMinuteSeries() throws {
        let reply = try klines("klines-15m.json")
        #expect(reply.interval == "15m")
        #expect(reply.candles.count == 140)
        let last = try #require(reply.candles.last)
        #expect(last.openTime == 1_796_725_800_000)
        #expect(last.open == 96451.146422)
        #expect(last.high == 96540.973969)
        #expect(last.low == 96433.811281)
        #expect(last.close == 96500)
        #expect(last.volume == 216.6)
        #expect(last.quoteVolume == 20_901_900)
        #expect(last.isRising)
    }

    @Test("四个周期的 BTC 夹具都按开盘时间升序、间隔等于周期，最后一根收在 96500")
    func everyIntervalIsAscendingAndEndsAtTheLastPrice() throws {
        let steps: [(String, Int64)] = [
            ("3m", 180_000), ("15m", 900_000), ("4h", 14_400_000), ("1d", 86_400_000),
        ]
        for (name, step) in steps {
            let reply = try klines("klines-\(name).json")
            #expect(reply.interval == name)
            #expect(reply.candles.count >= 100, "\(name) 要够 EMA(30) 与一屏 60 根还有得往回翻")
            for pair in zip(reply.candles, reply.candles.dropFirst()) {
                #expect(pair.1.openTime - pair.0.openTime == step, "\(name) 的间隔不对")
            }
            #expect(reply.candles.last?.close == 96500)
            for candle in reply.candles {
                #expect(candle.high >= max(candle.open, candle.close))
                #expect(candle.low <= min(candle.open, candle.close))
            }
        }
    }

    @Test("补尾巴的夹具只有最后一根，和整段里的最后一根一模一样")
    func theTailIsTheLastCandle() throws {
        for name in ["3m", "15m", "4h", "1d"] {
            let tail = try klines("klines-tail-\(name).json")
            let all = try klines("klines-\(name).json")
            #expect(tail.candles == [all.candles.last].compactMap { $0 })
        }
    }

    @Test("没有数据时 candles 是空数组")
    func decodesAnEmptySeries() throws {
        let reply = try klines("klines-empty.json")
        #expect(reply.candles.isEmpty)
    }

    @Test("开盘时间是超过 32 位的整数：照原样读出来，不丢位")
    func readsAMillisecondTimestampExactly() throws {
        let json = #"{"interval":"3m","candles":[{"t":1796726340001,"o":1,"h":2,"l":0.5,"c":1.5,"v":3,"qv":4}]}"#
        let reply = try JSONDecoder().decode(BinanceKlines.self, from: Data(json.utf8))
        #expect(reply.candles.first?.openTime == 1_796_726_340_001)
    }

    @Test("多出来的字段不碍事；缺了开高低收成交量成交额里任何一个都是解码失败，不是 0")
    func extraKeysAreIgnoredAndMissingOnesFail() {
        let extra = #"{"t":1,"o":1,"h":2,"l":0.5,"c":1.5,"v":3,"qv":4,"n":9}"#
        #expect((try? JSONDecoder().decode(BinanceCandle.self, from: Data(extra.utf8))) != nil)
        for missing in ["t", "o", "h", "l", "c", "v", "qv"] {
            var object: [String: Any] = ["t": 1, "o": 1, "h": 2, "l": 0.5, "c": 1.5, "v": 3, "qv": 4]
            object[missing] = nil
            let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
            #expect((try? JSONDecoder().decode(BinanceCandle.self, from: data)) == nil, "缺了 \(missing) 应当解码失败")
        }
    }

    @Test("平盘（收盘等于开盘）算涨：和图表库的习惯一致")
    func aDojiIsRising() {
        #expect(
            BinanceCandle(openTime: 0, open: 5, high: 6, low: 4, close: 5, volume: 1, quoteVolume: 1).isRising)
        #expect(
            !BinanceCandle(openTime: 0, open: 5, high: 6, low: 4, close: 4.99, volume: 1, quoteVolume: 1).isRising)
    }

    @Test("订阅夹具：没有订阅是空串，订阅了就是周期名")
    func decodesTheSubscription() throws {
        let none = try Fixture.decode(Envelope<BinanceCrossSubscription>.self, from: "binance/cross-none.json").data
        #expect(none == BinanceCrossSubscription(interval: ""))
        let three = try Fixture.decode(Envelope<BinanceCrossSubscription>.self, from: "binance/cross-3m.json").data
        #expect(three == BinanceCrossSubscription(interval: "3m"))
        let fifteen = try Fixture.decode(Envelope<BinanceCrossSubscription>.self, from: "binance/cross-15m.json").data
        #expect(fifteen == BinanceCrossSubscription(interval: "15m"))
    }

    @Test("改订阅的请求体带 symbol 与 interval，空串也要写出来（后端漏写回 400）")
    func encodesTheSubscriptionRequest() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(
            String(decoding: try encoder.encode(BinanceCrossRequest(symbol: "BTCUSDT", interval: "")), as: UTF8.self)
                == #"{"interval":"","symbol":"BTCUSDT"}"#)
        #expect(
            String(
                decoding: try encoder.encode(BinanceCrossRequest(symbol: "BTCUSDT", interval: "15m")),
                as: UTF8.self
            ) == #"{"interval":"15m","symbol":"BTCUSDT"}"#)
    }

    @Test("周期：五个接口取值，选择器仍只给四个由短到长，写法与币安一致")
    func theIntervals() {
        #expect(BinanceKlineInterval.allCases.map(\.rawValue) == ["3m", "5m", "15m", "4h", "1d"])
        #expect(BinanceKlineInterval.allCases.map(\.label) == ["3分", "5分", "15分", "4小时", "1天"])
        #expect(BinanceKlineInterval.pickerChoices.map(\.rawValue) == ["3m", "15m", "4h", "1d"])
        #expect(BinanceKlineInterval.pickerChoices.map(\.label) == ["3分", "15分", "4小时", "1天"])
        #expect(BinanceKlineInterval.standard == .minutes15)
    }
}
