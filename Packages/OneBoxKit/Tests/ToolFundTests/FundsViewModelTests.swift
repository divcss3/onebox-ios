import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 持仓页的读取、轮询与偏好，逐条对应 Web 的 `useFundPage.test.ts`、`FundView.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FundsViewModelTests {
    private let preferences = uniquePreferences()

    private func make(_ api: ScriptedFundsAPI, clock: ManualClock = ManualClock()) -> FundsViewModel {
        FundsViewModel(api: api, preferences: preferences.preferences, clock: clock)
    }

    // MARK: 第一次读之前与读失败

    @Test("读到之前是「正在加载」：没有数据、没有排好的持仓、没有刷新失败")
    func nothingBeforeTheFirstRead() {
        defer { preferences.cleanUp() }
        let vm = make(ScriptedFundsAPI())
        #expect(vm.state.isLoading)
        #expect(vm.payload == nil)
        #expect(vm.sortedFunds.isEmpty)
        #expect(!vm.refreshFailed)
    }

    @Test("读到了：状态是有数据，接口只问了一次")
    func loadReadsTheFunds() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.state.value == samplePayload())
        #expect(vm.payload?.funds.count == 1)
        #expect(!vm.refreshFailed)
        #expect(api.calls == 1)
    }

    @Test("第一次就失败：写下服务器的原话，没有旧数据可留；重试读到后恢复")
    func firstFailureThenRetry() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.answer = { .failure(fundsFailure) }
        let vm = make(api)
        await vm.load()
        #expect(vm.state.failureMessage == "基金服务暂时读不出持仓")
        #expect(vm.payload == nil)
        #expect(!vm.refreshFailed)

        api.answer = { .success(samplePayload()) }
        await vm.refresh()
        #expect(vm.state.value != nil)
        #expect(!vm.refreshFailed)
    }

    @Test("失败态下点重试：先回到「正在加载」，不让失败提示一直挂着")
    func retryShowsLoadingFirst() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.answer = { .failure(fundsNetworkDown) }
        let vm = make(api)
        await vm.load()
        #expect(vm.state.failureMessage != nil)

        api.answer = { .success(samplePayload()) }
        api.hold.isOn = true
        let retry = Task { await vm.refresh() }
        #expect(await eventually { vm.state.isLoading })
        api.hold.release()
        await retry.value
        #expect(vm.state.value != nil)
    }

    @Test("之后某次读失败：留着上一份数据并标出「暂时刷新不了」，读到了就恢复")
    func laterFailureKeepsTheDataThenRecovers() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let vm = make(api)
        await vm.load()
        let before = vm.payload

        api.answer = { .failure(fundsNetworkDown) }
        await vm.load()
        #expect(vm.payload == before)
        #expect(vm.refreshFailed)

        api.answer = { .success(samplePayload(funds: [sampleFund(id: 7)])) }
        await vm.load()
        #expect(vm.payload?.funds.map(\.id) == [7])
        #expect(!vm.refreshFailed)
    }

    @Test("读取被取消（离开页面时）不是失败：第一次读被取消还是「正在加载」，已有的数据也不动")
    func cancellationIsNotAFailure() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.throwsCancellation = true
        let vm = make(api)
        await vm.load()
        #expect(vm.state.isLoading)
        #expect(!vm.refreshFailed)

        api.throwsCancellation = false
        await vm.load()
        api.throwsCancellation = true
        await vm.load()
        #expect(vm.payload != nil)
        #expect(!vm.refreshFailed)
    }

    @Test("两次读取重叠时只认最后发出的那一次：先发出的旧答案晚到，不盖掉新的")
    func theNewestReadWins() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let older = samplePayload(funds: [sampleFund(id: 1)])
        let newer = samplePayload(funds: [sampleFund(id: 2)])
        api.answer = { [unowned api] in .success(api.calls == 1 ? older : newer) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.load()
        #expect(vm.payload == newer)

        api.firstCallHold.release()
        await first.value
        #expect(vm.payload == newer)
        #expect(api.calls == 2)
    }

    // MARK: 轮询

    @Test("开始就读一次，之后每 5 分钟读一次")
    func pollsEveryFiveMinutes() async {
        defer { preferences.cleanUp() }
        let clock = ManualClock()
        let api = ScriptedFundsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(299))
        #expect(api.calls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("轮询间隔是 5 分钟，与 Web 一致")
    func theIntervalMatchesTheWeb() {
        #expect(FundsViewModel.refreshInterval == .seconds(300))
    }

    @Test("开始是幂等的：页面再出现一次不会多开一路轮询")
    func startIsIdempotent() async {
        defer { preferences.cleanUp() }
        let clock = ManualClock()
        let api = ScriptedFundsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        vm.stop()
    }

    @Test("进了后台不轮询，回到前台立刻补读一次")
    func pausesInTheBackground() async {
        defer { preferences.cleanUp() }
        let clock = ManualClock()
        let api = ScriptedFundsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        vm.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.calls == 1)

        vm.resume()
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("停了再开始：重新轮询，而不是因为留着旧的轮询什么也不做")
    func startAfterStopPollsAgain() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let vm = make(api, clock: ManualClock())
        vm.start()
        #expect(await eventually { api.calls == 1 })
        vm.stop()
        vm.start()
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("轮询时点刷新并入正在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.hold.isOn = true
        let vm = make(api, clock: ManualClock())
        vm.start()
        #expect(await eventually { api.hold.count == 1 })

        let refresh = Task { await vm.refresh() }
        // 并入的话不会有第二个请求；另发一个的话它也会停在闸前，给它一小会儿露出来。
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 1 } == false)
        api.hold.release()
        await refresh.value
        #expect(api.calls == 1)
        #expect(vm.payload != nil)
        vm.stop()
    }

    // MARK: 偏好

    @Test("没存过偏好：按市值降序，持仓展开")
    func startsFromTheDefaults() {
        defer { preferences.cleanUp() }
        let vm = make(ScriptedFundsAPI())
        #expect(vm.sort == .standard)
        #expect(vm.holdingsOpen)
    }

    @Test("存过的偏好在新开的页面上沿用")
    func startsFromStoredPreferences() {
        defer { preferences.cleanUp() }
        preferences.preferences.write(sort: FundSort(field: .totalReturn, desc: false))
        preferences.preferences.write(holdingsOpen: false)
        let vm = make(ScriptedFundsAPI())
        #expect(vm.sort == FundSort(field: .totalReturn, desc: false))
        #expect(!vm.holdingsOpen)
    }

    @Test("点排序：正在用的那一项切换方向，另一项默认降序，每次都记下来")
    func pickingTheSort() {
        defer { preferences.cleanUp() }
        let vm = make(ScriptedFundsAPI())
        vm.pick(.value)
        #expect(vm.sort == FundSort(field: .value, desc: false))
        #expect(preferences.preferences.readSort() == vm.sort)
        vm.pick(.daily)
        #expect(vm.sort == FundSort(field: .daily, desc: true))
        #expect(preferences.preferences.readSort() == vm.sort)
    }

    @Test("持仓按当前排序排好；换排序后顺序跟着变")
    func sortedFundsFollowTheSort() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.answer = {
            .success(
                samplePayload(funds: [
                    sampleFund(id: 1, value: 100, daily: -1, totalReturn: 5),
                    sampleFund(id: 2, value: 300, daily: 3, totalReturn: -5),
                    sampleFund(id: 3, value: 200, daily: 0, totalReturn: 0),
                ]))
        }
        let vm = make(api)
        await vm.load()
        #expect(vm.sortedFunds.map(\.id) == [2, 3, 1])
        vm.pick(.daily)
        #expect(vm.sortedFunds.map(\.id) == [2, 3, 1])
        vm.pick(.daily)
        #expect(vm.sortedFunds.map(\.id) == [1, 3, 2])
        vm.pick(.totalReturn)
        #expect(vm.sortedFunds.map(\.id) == [1, 3, 2])
    }

    @Test("折叠持仓：记下来；重复设成同一个值不重复写")
    func collapsingTheHoldings() {
        defer { preferences.cleanUp() }
        let vm = make(ScriptedFundsAPI())
        vm.setHoldingsOpen(false)
        #expect(!vm.holdingsOpen)
        #expect(!preferences.preferences.readHoldingsOpen())
        vm.setHoldingsOpen(true)
        #expect(vm.holdingsOpen)
        #expect(preferences.preferences.readHoldingsOpen())
    }
}
