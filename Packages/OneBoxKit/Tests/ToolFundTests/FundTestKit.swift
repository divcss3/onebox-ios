import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

// 样例数据都是明显编出来的（`示例…`、`00000x`），不取自真实持仓。

/// sampleFund 造一只基金；没特别指定的字段取一组彼此说得通的默认值。
func sampleFund(
    id: Int = 1, code: String = "000001", name: String = "示例基金", nav: Double? = 1.5,
    navDate: String? = "2026-12-07", changePct: Double? = 0.5, shares: Double = 100, cost: Double = 140,
    value: Double = 150, daily: Double = 2, holdingReturn: Double = 10, realized: Double = 0,
    totalReturn: Double = 10, dcaAmount: Double = 0, pending: [PendingItem] = []
) -> Fund {
    Fund(
        id: id, code: code, name: name, nav: nav, navDate: navDate, changePct: changePct, shares: shares,
        cost: cost, value: value, daily: daily, holdingReturn: holdingReturn, realized: realized,
        totalReturn: totalReturn, dcaAmount: dcaAmount, pending: pending, createdAt: "2026-01-01T00:00:00Z")
}

func sampleSummary(
    value: Double = 150, daily: Double = 2, totalReturn: Double = 10, navDate: String? = "2026-12-07"
) -> FundSummary {
    FundSummary(
        value: value, cost: 140, daily: daily, holdingReturn: 10, realized: 0, totalReturn: totalReturn,
        navDate: navDate)
}

func samplePayload(
    funds: [Fund]? = nil, archived: [ArchivedFund] = [], summary: FundSummary = sampleSummary(),
    behind: Bool = false, calendarDegraded: Bool = false
) -> FundsPayload {
    FundsPayload(
        today: "2026-12-08", summary: summary, funds: funds ?? [sampleFund()], archived: archived,
        nav: NavStatus(latestDate: "2026-12-07", expectedDate: "2026-12-07", behind: behind),
        calendarDegraded: calendarDegraded)
}

func sampleArchived(id: Int = 9) -> ArchivedFund {
    ArchivedFund(
        id: id, code: "000009", name: "示例旧基金", archivedAt: "2026-06-01", realized: 50, totalReturn: 50)
}

/// uniquePreferences 造一份只属于这条测试的偏好：套件名独一无二，才不会读到别的测试或真实数据留下的值。
func uniquePreferences() -> (preferences: FundPreferences, cleanUp: @Sendable () -> Void) {
    let name = "fund-tests-\(UUID().uuidString)"
    return (
        FundPreferences(suiteName: name),
        { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
    )
}

/// ScriptedFundsAPI 是按剧本回答的假接口：能停在半路，也能记下被问了几次。
@MainActor
final class ScriptedFundsAPI: FundsAPI {
    /// answer 决定回什么，默认是一份有一只基金的持仓。回答在请求发出的那一刻就定下，挂起不改变它。
    var answer: () -> Result<FundsPayload, ApiError> = { .success(samplePayload()) }
    /// throwsCancellation 为真时直接抛 `CancellationError`，而任务本身并没有被取消：某些封装会这样收场。
    var throwsCancellation = false
    let hold = Hold()
    /// firstCallHold 只拦第一次请求：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstCallHold = Hold()

    private(set) var calls = 0

    func funds() async throws -> FundsPayload {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}

/// 后端读取失败时的两句原话与一次断网。
let fundsFailure = ApiError(status: 500, message: "基金服务暂时读不出持仓")
let fundsNetworkDown = ApiError(status: 0, message: "网络连接失败，请检查网络后重试")
