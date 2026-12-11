import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolFund

// 样例点都是明显编出来的，不取自真实持仓。

/// point 造一个历史点；累计收益、成本、市值没特别指定的取一组说得通的默认值。
func point(
    _ date: String, daily: Double = 0, total: Double = 0, cost: Double = 1000, value: Double = 1000,
    realized: Double = 0
) -> FundHistoryPoint {
    FundHistoryPoint(
        date: date, value: value, cost: cost, daily: daily, totalReturn: total, realized: realized)
}

func sampleHistory(
    today: String = "2026-12-08", points: [FundHistoryPoint]? = nil, restDays: [String] = []
) -> FundHistory {
    let list =
        points ?? [point("2026-12-04", daily: 5, total: 5), point("2026-12-07", daily: 3, total: 8)]
    return FundHistory(
        today: today, firstDate: list.first?.date, latestDate: list.last?.date, points: list,
        restDays: restDays)
}

/// ScriptedHistoryAPI 是按剧本回答的假曲线接口：能停在半路，也能记下被问了几次。
@MainActor
final class ScriptedHistoryAPI: FundHistoryAPI {
    var answer: () -> Result<FundHistory, ApiError> = { .success(sampleHistory()) }
    var throwsCancellation = false
    let hold = Hold()
    /// firstCallHold 只拦第一次请求：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstCallHold = Hold()

    private(set) var calls = 0

    func history() async throws -> FundHistory {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

let historyFailure = ApiError(status: 500, message: "基金服务暂时读不出历史曲线")
