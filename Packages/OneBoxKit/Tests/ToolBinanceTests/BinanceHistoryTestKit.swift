import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolBinance

func makeDay(_ date: String, _ pnl: Double, ratio: Double? = nil) -> BinanceCalendarDay {
    let opening = 1000.0
    return BinanceCalendarDay(date: date, pnl: pnl, ratio: ratio ?? (pnl / opening))
}

func makePeriod(_ label: String, _ pnl: Double, opening: Double = 1000) -> BinancePeriod {
    BinancePeriod(label: label, pnl: pnl, opening: opening, ratio: pnl / opening)
}

func makeHistory(
    first: String = "2026-11-01", today: String = "2026-11-24", days: [BinanceCalendarDay] = [],
    months: [BinancePeriod] = [], years: [BinancePeriod] = []
) -> BinanceHistory {
    BinanceHistory(first: first, today: today, days: days, months: months, years: years)
}

func makeStats(total: Double = 12.5) -> BinanceStats {
    let start = 1000.0
    return BinanceStats(
        startCapital: start, capital: start + total, total: makePeriod("total", total),
        today: makePeriod("2026-11-24", 3.2), month: makePeriod("2026-11", 12.5), year: makePeriod("2026", 12.5))
}

func refusal(_ status: Int, _ code: String, _ message: String) -> ApiError {
    ApiError(status: status, message: message, data: ["code": JSONValue.string(code)])
}

let binanceFailure = ApiError(status: 500, message: "币安服务暂时读不出历史")

/// ScriptedHistoryAPI 是按剧本回答的假日历接口。
@MainActor
final class ScriptedHistoryAPI: BinanceHistoryAPI {
    var answer: () -> Result<BinanceHistoryReply, ApiError> = {
        .success(BinanceHistoryReply(history: makeHistory()))
    }
    var throwsCancellation = false
    let hold = Hold()
    let firstCallHold = Hold()

    private(set) var calls = 0

    func history() async throws -> BinanceHistoryReply {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}
