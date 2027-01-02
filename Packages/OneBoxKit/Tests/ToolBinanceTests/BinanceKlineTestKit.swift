import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolBinance

// K 线的样例数据对应 Web 的 `fixtures.ts`：第 `index` 根三分钟 K 线，开盘时刻随序号走，收盘价逐根涨 0.5，
// 所以三条均线的排列和走向是确定的。数字都是编出来的。

/// klineStart 是第 0 根开盘的时刻：2026-11-24 00:00 UTC（北京时间 08:00），与 Web 的 `CANDLE_START` 一样。
let klineStart: Int64 = 1_795_478_400_000
let klineStep: Int64 = 3 * 60_000

func candle(_ index: Int, close: Double? = nil) -> BinanceCandle {
    let close = close ?? 600 + Double(index) * 0.5
    return BinanceCandle(
        openTime: klineStart + Int64(index) * klineStep, open: close - 0.25, high: close + 1, low: close - 1,
        close: close, volume: 10, quoteVolume: 10 * close)
}

/// candles 是序号 `from` 到 `to`（含）的三分钟 K 线。
func candles(_ from: Int, _ to: Int) -> [BinanceCandle] {
    (from...to).map { candle($0) }
}

func klinesReply(_ list: [BinanceCandle], interval: String = "3m") -> BinanceKlines {
    BinanceKlines(interval: interval, candles: list)
}

/// ScriptedKlineAPI 是按剧本回答的假 K 线接口：回答按先后取，用完之后回空数组；能让指定的第几次请求停在半路，
/// 也记下每次请求问的是哪个周期、从哪根起。
@MainActor
final class ScriptedKlineAPI: BinanceKlineAPI {
    struct Call: Equatable {
        let interval: BinanceKlineInterval
        let from: Int64?
    }

    /// answers 是还没用掉的回答，最前面的先用。
    var answers: [Result<BinanceKlines, ApiError>] = []
    private(set) var calls: [Call] = []
    private var holds: [Int: Hold] = [:]

    /// answer 排一个成功的回答。
    func answer(_ list: [BinanceCandle], interval: String = "3m") {
        answers.append(.success(klinesReply(list, interval: interval)))
    }

    /// fail 排一个失败的回答。
    func fail(_ error: ApiError) {
        answers.append(.failure(error))
    }

    /// hold 让第 `call` 次（从 1 数起）请求停在半路，直到放行。
    func hold(call: Int) -> Hold {
        let hold = Hold()
        hold.isOn = true
        holds[call] = hold
        return hold
    }

    func klines(symbol: String, interval: BinanceKlineInterval, from: Int64?) async throws -> BinanceKlines {
        calls.append(Call(interval: interval, from: from))
        let number = calls.count
        let result: Result<BinanceKlines, ApiError> =
            answers.isEmpty ? .success(klinesReply([])) : answers.removeFirst()
        await holds[number]?.wait()
        return try result.get()
    }
}

/// ScriptedCrossAPI 是按剧本回答的假订阅接口：读与改各有一套回答，能停在半路，也记下收到的每次改动。
@MainActor
final class ScriptedCrossAPI: BinanceCrossAPI {
    /// readAnswer 是读订阅的回答，默认「没有订阅」。
    var readAnswer: Result<BinanceCrossSubscription, ApiError> = .success(BinanceCrossSubscription(interval: ""))
    /// saveAnswer 是改订阅的回答；nil 就照实回「保存成了请求的那个周期」。
    var saveAnswer: Result<BinanceCrossSubscription, ApiError>?
    let readHold = Hold()
    let saveHold = Hold()
    private(set) var reads = 0
    /// saves 是收到的每次改动，按先后。
    private(set) var saves: [String] = []

    func cross(symbol: String) async throws -> BinanceCrossSubscription {
        reads += 1
        let result = readAnswer
        await readHold.wait()
        return try result.get()
    }

    func setCross(symbol: String, interval: String) async throws -> BinanceCrossSubscription {
        saves.append(interval)
        let result = saveAnswer ?? .success(BinanceCrossSubscription(interval: interval))
        await saveHold.wait()
        return try result.get()
    }
}
