import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 曲线的读取行为对齐 Web 的 `useFundPage.ts`：并发只认最后一次，失败而有旧数据就留着旧的，取消不是失败。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FundHistoryModelTests {
    @Test("读到之前是加载中，读到之后有曲线")
    func loads() async {
        let api = ScriptedHistoryAPI()
        let model = FundHistoryModel(api: api)
        #expect(model.state.isLoading)
        #expect(model.history == nil)
        await model.load()
        #expect(model.history == sampleHistory())
        #expect(!model.refreshFailed)
        #expect(api.calls == 1)
    }

    @Test("第一次就失败：失败态，写服务器的原话")
    func firstReadFails() async {
        let api = ScriptedHistoryAPI()
        api.answer = { .failure(historyFailure) }
        let model = FundHistoryModel(api: api)
        await model.load()
        #expect(model.state.failureMessage == "基金服务暂时读不出历史曲线")
        #expect(model.history == nil)
        #expect(!model.refreshFailed, "没有旧数据可留，不是「刷新失败」，是失败")
    }

    @Test("重试：失败态先回到加载中，再读")
    func retryGoesBackToLoading() async {
        let api = ScriptedHistoryAPI()
        api.answer = { .failure(historyFailure) }
        let model = FundHistoryModel(api: api)
        await model.load()
        api.hold.isOn = true
        api.answer = { .success(sampleHistory()) }
        let retrying = Task { await model.load() }
        #expect(await eventually { api.hold.count == 1 })
        #expect(model.state.isLoading)
        api.hold.release()
        await retrying.value
        #expect(model.history == sampleHistory())
    }

    @Test("已有数据时刷新失败：留着旧的，并标出「刷新失败」；下一次成功就清掉")
    func staleDataIsKept() async {
        let api = ScriptedHistoryAPI()
        let model = FundHistoryModel(api: api)
        await model.load()
        api.answer = { .failure(historyFailure) }
        await model.load()
        #expect(model.history == sampleHistory())
        #expect(model.refreshFailed)
        api.answer = { .success(sampleHistory(today: "2026-12-09")) }
        await model.load()
        #expect(model.history?.today == "2026-12-09")
        #expect(!model.refreshFailed)
    }

    @Test("已有数据时再读：保持原样在后台刷新，不闪回加载中")
    func refreshingKeepsTheContent() async {
        let api = ScriptedHistoryAPI()
        let model = FundHistoryModel(api: api)
        await model.load()
        api.hold.isOn = true
        let refreshing = Task { await model.load() }
        #expect(await eventually { api.hold.count == 1 })
        #expect(model.history == sampleHistory())
        api.hold.release()
        await refreshing.value
    }

    @Test("并发的两次读取：只有最后发出的那次能写进页面，晚到的旧答案丢掉")
    func lateOldAnswerIsDropped() async {
        let api = ScriptedHistoryAPI()
        let older = sampleHistory(today: "2026-12-07")
        let newer = sampleHistory(today: "2026-12-08")
        api.answer = { [unowned api] in .success(api.calls == 1 ? older : newer) }
        api.firstCallHold.isOn = true
        let model = FundHistoryModel(api: api)
        let first = Task { await model.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await model.load()
        #expect(model.history?.today == "2026-12-08")
        api.firstCallHold.release()
        await first.value
        #expect(model.history?.today == "2026-12-08", "旧的晚到也不盖掉新的")
    }

    @Test("取消不是失败：任务被取消时什么也不改")
    func cancellationIsSilent() async {
        let api = ScriptedHistoryAPI()
        api.throwsCancellation = true
        let model = FundHistoryModel(api: api)
        await model.load()
        #expect(model.state.isLoading, "没有结果就还是加载中")
        #expect(!model.refreshFailed)
    }

    @Test("读取走 GET /api/fund/history，不带请求体")
    func readsTheHistory() async throws {
        let h = APIHarness()
        let body = String(decoding: try Fixture.data("fund/history.json"), as: UTF8.self)
        h.transport.stub("GET", "/api/fund/history", .json(body))
        let history = try await LiveFundAPI(client: h.api).history()
        #expect(history.points.count == 74)
        let sent = try #require(h.transport.lastRequest)
        #expect(sent.method == "GET")
        #expect(sent.path == "/api/fund/history")
        #expect(sent.body == nil)
    }

    @Test("服务器报错时抛它的原话")
    func failureCarriesTheServersWords() async {
        let h = APIHarness()
        h.transport.stub("GET", "/api/fund/history", .apiFailure(status: 500, message: "基金服务暂时读不出历史曲线"))
        do {
            _ = try await LiveFundAPI(client: h.api).history()
            Issue.record("应当抛错")
        } catch let error as ApiError {
            #expect(error.status == 500)
            #expect(error.message == "基金服务暂时读不出历史曲线")
        } catch {
            Issue.record("抛的不是 ApiError：\(error)")
        }
    }
}

/// 持仓页每读一轮，列表与曲线同时发出、一起读完（与 Web 的 `load` 一致）。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FundsViewModelHistoryTests {
    private let preferences = uniquePreferences()

    private func make(_ funds: ScriptedFundsAPI, _ curve: ScriptedHistoryAPI) -> (FundsViewModel, FundHistoryModel) {
        let history = FundHistoryModel(api: curve)
        return (
            FundsViewModel(api: funds, history: history, preferences: preferences.preferences, clock: ManualClock()),
            history
        )
    }

    @Test("读一轮：列表与曲线都读到")
    func bothAreRead() async {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        let (model, history) = make(funds, curve)
        await model.refresh()
        #expect(model.payload != nil)
        #expect(history.history != nil)
        #expect(funds.calls == 1 && curve.calls == 1)
    }

    @Test("两个读取同时发出：一个还没回来时另一个已经发出")
    func theyRunTogether() async {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        funds.hold.isOn = true
        let (model, _) = make(funds, curve)
        let reading = Task { await model.refresh() }
        #expect(await eventually { funds.hold.count == 1 && curve.calls == 1 }, "列表被拦着，曲线照样发出")
        funds.hold.release()
        await reading.value
    }

    @Test("下拉刷新要等两个都读完才算完")
    func refreshWaitsForBoth() async {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        curve.hold.isOn = true
        let (model, history) = make(funds, curve)
        let finished = Flag()
        let reading = Task {
            await model.refresh()
            finished.set()
        }
        #expect(await eventually { curve.hold.count == 1 })
        #expect(model.payload != nil, "列表已经读到")
        #expect(!finished.value, "曲线还没回来，刷新就没完")
        curve.hold.release()
        await reading.value
        #expect(finished.value)
        #expect(history.history != nil)
    }

    @Test("曲线失败不影响列表，列表失败也不影响曲线")
    func failuresAreIndependent() async {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        curve.answer = { .failure(historyFailure) }
        let (model, history) = make(funds, curve)
        await model.refresh()
        #expect(model.payload != nil)
        #expect(history.state.failureMessage == "基金服务暂时读不出历史曲线")

        let (funds2, curve2) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        funds2.answer = { .failure(fundsFailure) }
        let (model2, history2) = make(funds2, curve2)
        await model2.refresh()
        #expect(model2.state.failureMessage == "基金服务暂时读不出持仓")
        #expect(history2.history != nil)
    }

    @Test("写成功后的重读：列表与曲线都重读（写会改曲线）")
    func reloadReadsBoth() async {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        let (model, _) = make(funds, curve)
        await model.refresh()
        await model.reload()
        #expect(funds.calls == 2 && curve.calls == 2)
    }

    @Test("没有曲线的视图模型（不带 history）只读列表")
    func withoutHistory() async {
        defer { preferences.cleanUp() }
        let funds = ScriptedFundsAPI()
        let model = FundsViewModel(api: funds, preferences: preferences.preferences, clock: ManualClock())
        await model.refresh()
        #expect(model.payload != nil)
        #expect(model.history == nil)
    }

    @Test("轮询每轮读两个")
    func pollingReadsBoth() async throws {
        defer { preferences.cleanUp() }
        let (funds, curve) = (ScriptedFundsAPI(), ScriptedHistoryAPI())
        let (model, _) = make(funds, curve)
        defer { model.stop() }
        model.start()
        try #require(await eventually { funds.calls == 1 && curve.calls == 1 })
    }
}

/// Flag 是测试里记「某件事发生过没有」的小盒子。
@MainActor
private final class Flag {
    private(set) var value = false
    func set() { value = true }
}
