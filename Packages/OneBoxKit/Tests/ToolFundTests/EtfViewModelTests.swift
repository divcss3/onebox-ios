import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 纳指 ETF 卡的读取行为对齐 Web 的 `NasdaqEtf.vue`：每 30 秒轮询，并发只认最后一次，
/// 失败而有旧数据就留着旧的并标出，整块第一次就读不到才是失败态，取消不是失败。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct EtfViewModelTests {
    private func make(_ api: ScriptedEtfAPI, clock: ManualClock = ManualClock()) -> EtfViewModel {
        EtfViewModel(api: api, clock: clock)
    }

    // MARK: 读取

    @Test("读到之前是加载中：没有数据、没有刷新失败，默认按含金量排")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedEtfAPI())
        #expect(vm.state.isLoading)
        #expect(vm.snapshot == nil)
        #expect(!vm.refreshFailed)
        #expect(!vm.isRefreshing)
        #expect(vm.sort == .real)
    }

    @Test("读到了：状态是有数据，接口只问了一次")
    func loads() async {
        let api = ScriptedEtfAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.snapshot == sampleEtfSnapshot())
        #expect(!vm.refreshFailed)
        #expect(api.calls == 1)
    }

    @Test("第一次就整块读不到：失败态，写服务器的原话，没有旧数据可留；重试读到后恢复")
    func firstFailureThenRetry() async {
        let api = ScriptedEtfAPI()
        api.answer = { .failure(etfFailure) }
        let vm = make(api)
        await vm.load()
        #expect(vm.state.failureMessage == "取不到纳指 ETF 数据，请稍后再试")
        #expect(vm.snapshot == nil)
        #expect(!vm.refreshFailed, "没有旧数据可留，不是「刷新失败」，是失败")

        api.answer = { .success(sampleEtfSnapshot()) }
        await vm.load()
        #expect(vm.snapshot == sampleEtfSnapshot())
        #expect(vm.state.failureMessage == nil)
    }

    @Test("失败态下重试：先回到加载中，再读")
    func retryShowsLoadingFirst() async {
        let api = ScriptedEtfAPI()
        api.answer = { .failure(etfFailure) }
        let vm = make(api)
        await vm.load()
        api.hold.isOn = true
        api.answer = { .success(sampleEtfSnapshot()) }
        let retrying = Task { await vm.load() }
        #expect(await eventually { api.hold.count == 1 })
        #expect(vm.state.isLoading)
        api.hold.release()
        await retrying.value
        #expect(vm.snapshot != nil)
    }

    @Test("已有数据时刷新失败：留着旧的，并标出「刷新失败」；下一次成功就清掉")
    func staleDataIsKept() async {
        let api = ScriptedEtfAPI()
        let vm = make(api)
        await vm.load()
        api.answer = { .failure(etfFailure) }
        await vm.load()
        #expect(vm.snapshot == sampleEtfSnapshot())
        #expect(vm.refreshFailed)
        api.answer = { .success(sampleEtfSnapshot(navDate: "2026-10-23")) }
        await vm.load()
        #expect(vm.snapshot?.navDate == "2026-10-23")
        #expect(!vm.refreshFailed)
    }

    @Test("已有数据时再读：保持原样在后台刷新，不闪回加载中")
    func refreshingKeepsTheContent() async {
        let api = ScriptedEtfAPI()
        let vm = make(api)
        await vm.load()
        api.hold.isOn = true
        let refreshing = Task { await vm.load() }
        #expect(await eventually { api.hold.count == 1 })
        #expect(vm.snapshot == sampleEtfSnapshot())
        api.hold.release()
        await refreshing.value
    }

    @Test("读取被取消（离开页面时）不是失败：第一次读被取消还是加载中，已有的数据也不动")
    func cancellationIsNotAFailure() async {
        let api = ScriptedEtfAPI()
        api.throwsCancellation = true
        let vm = make(api)
        await vm.load()
        #expect(vm.state.isLoading)
        #expect(!vm.refreshFailed)

        api.throwsCancellation = false
        await vm.load()
        api.throwsCancellation = true
        await vm.load()
        #expect(vm.snapshot != nil)
        #expect(!vm.refreshFailed)
    }

    @Test("两次读取重叠时只认最后发出的那一次：先发出的旧答案晚到，不盖掉新的")
    func theNewestReadWins() async {
        let api = ScriptedEtfAPI()
        let older = sampleEtfSnapshot(navDate: "2026-10-21")
        let newer = sampleEtfSnapshot(navDate: "2026-10-22")
        api.answer = { [unowned api] in .success(api.calls == 1 ? older : newer) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let first = Task { await vm.load() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.load()
        #expect(vm.snapshot == newer)

        api.firstCallHold.release()
        await first.value
        #expect(vm.snapshot == newer)
        #expect(api.calls == 2)
    }

    @Test("名单是空的也是读到了：状态是有数据（空的），由卡片写「暂无数据」，不算失败")
    func anEmptyListIsStillLoaded() async {
        let api = ScriptedEtfAPI()
        api.answer = { .success(sampleEtfSnapshot(items: [])) }
        let vm = make(api)
        await vm.load()
        #expect(vm.snapshot?.items.isEmpty == true)
        #expect(vm.state.failureMessage == nil)
        #expect(!vm.refreshFailed)
    }

    // MARK: 轮询

    @Test("开始就读一次，之后每 30 秒读一次")
    func pollsEveryThirtySeconds() async {
        let clock = ManualClock()
        let api = ScriptedEtfAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(29))
        #expect(api.calls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    @Test("轮询间隔是 30 秒，与 Web 一致")
    func theIntervalMatchesTheWeb() {
        #expect(EtfViewModel.refreshInterval == .seconds(30))
    }

    @Test("开始是幂等的：页面再出现一次不会多开一路轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedEtfAPI()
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
        let clock = ManualClock()
        let api = ScriptedEtfAPI()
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
        let api = ScriptedEtfAPI()
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.calls == 1 })
        vm.stop()
        vm.start()
        #expect(await eventually { api.calls == 2 })
        vm.stop()
    }

    // MARK: 刷新

    @Test("点刷新并入正在跑的那次读取，不多发一个请求；转圈从点下去到读完")
    func refreshJoinsTheReadInFlight() async {
        let api = ScriptedEtfAPI()
        api.hold.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.hold.count == 1 })
        #expect(!vm.isRefreshing, "后台轮询的那次不转圈，只有用户点的才转")

        let refresh = Task { await vm.refresh() }
        #expect(await eventually { vm.isRefreshing })
        // 并入的话不会有第二个请求；另发一个的话它也会停在闸前，给它一小会儿露出来。
        #expect(await eventually(timeout: .milliseconds(200)) { api.calls > 1 } == false)
        api.hold.release()
        await refresh.value
        #expect(api.calls == 1)
        #expect(vm.snapshot != nil)
        #expect(!vm.isRefreshing)
        vm.stop()
    }

    @Test("没开始轮询时点刷新也读：直接读一次")
    func refreshWithoutPolling() async {
        let api = ScriptedEtfAPI()
        let vm = make(api)
        await vm.refresh()
        #expect(api.calls == 1)
        #expect(vm.snapshot != nil)
        #expect(!vm.isRefreshing)
    }

    @Test("刷新失败也要把转圈收掉，免得按钮一直转")
    func spinnerStopsAfterAFailure() async {
        let api = ScriptedEtfAPI()
        api.answer = { .failure(etfFailure) }
        let vm = make(api)
        await vm.refresh()
        #expect(!vm.isRefreshing)
        #expect(vm.state.failureMessage != nil)
    }

    // MARK: 排序

    @Test("排序是页面里的选择：换了就是换了，轮询读到新数据不会把它改回去")
    func sortSurvivesNewData() async {
        let api = ScriptedEtfAPI()
        let vm = make(api)
        await vm.load()
        vm.sort = .premium
        await vm.load()
        #expect(vm.sort == .premium)
    }
}
