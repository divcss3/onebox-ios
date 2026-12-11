import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 读取、轮询与服务上的三个操作，逐条对应 Web 的 `RewardsView.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RewardsViewModelTests {
    private func make(
        _ api: ScriptedRewardsAPI, toasts: ToastCenter = ToastCenter(), clock: ManualClock = ManualClock()
    ) -> RewardsViewModel {
        RewardsViewModel(context: rewardsContext(toasts: toasts), api: api, clock: clock)
    }

    private func running(_ run: RunSummary? = nil) -> Overview {
        sampleOverview(service: sampleService(state: .running), run: run)
    }

    // MARK: 第一次读之前与读失败

    @Test("读到之前什么都没有：是「正在加载」，没有总览，也没有刷新失败")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedRewardsAPI())
        #expect(vm.load.isLoading)
        #expect(vm.overview == nil)
        #expect(!vm.refreshFailed)
        #expect(!vm.isPending)
        #expect(!vm.canRun)
        #expect(!vm.canApply)
    }

    @Test("读到后记下服务器给的总览")
    func firstReadFillsTheOverview() async {
        let vm = make(ScriptedRewardsAPI())
        await vm.fetchOverview()
        #expect(vm.overview == sampleOverview())
        #expect(!vm.refreshFailed)
    }

    @Test("第一次就失败：写下服务器的原话，没有总览；点重试读到后清掉失败")
    func firstReadFailureThenRetry() async {
        let api = ScriptedRewardsAPI(overviews: [.failure(networkDown), .success(sampleOverview())])
        let vm = make(api)
        await vm.fetchOverview()
        #expect(vm.load.failureMessage == "网络连接失败，请检查网络后重试")
        #expect(vm.overview == nil)

        await vm.retry()
        #expect(vm.load.failureMessage == nil)
        #expect(vm.overview == sampleOverview())
    }

    @Test("点重试时先回到「正在加载」，再读")
    func retryGoesBackToLoadingFirst() async {
        let api = ScriptedRewardsAPI(overviews: [.failure(networkDown), .success(sampleOverview())])
        let vm = make(api)
        await vm.fetchOverview()
        api.holdOverview.isOn = true
        let retrying = Task { await vm.retry() }
        #expect(await eventually { api.holdOverview.count == 1 })
        #expect(vm.load.isLoading)
        api.holdOverview.release()
        await retrying.value
        #expect(vm.overview != nil)
    }

    @Test("之后某次读失败：留着上一次的内容并记下失败，下一次读到了就恢复")
    func laterFailureKeepsWhatItHasThenRecovers() async {
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview()), .failure(networkDown), .success(sampleOverview()),
        ])
        let vm = make(api)
        await vm.fetchOverview()
        await vm.fetchOverview()
        #expect(vm.refreshFailed)
        #expect(vm.overview == sampleOverview(), "失败了旧内容照常显示")
        #expect(vm.load.failureMessage == nil, "有旧内容时不换成整页的失败")
        await vm.fetchOverview()
        #expect(!vm.refreshFailed)
    }

    @Test("读取被取消不算失败")
    func aCancelledReadIsNotAFailure() async {
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview()), .success(sampleOverview())])
        let vm = make(api)
        await vm.fetchOverview()
        api.holdOverview.isOn = true
        let read = Task { await vm.fetchOverview() }
        #expect(await eventually { api.holdOverview.count == 1 })
        read.cancel()
        api.holdOverview.release()
        await read.value
        #expect(!vm.refreshFailed)
        #expect(vm.overview == sampleOverview())
    }

    @Test("接口抛出 CancellationError 而任务并没有被取消：也不算失败，现有内容原样留着")
    func aStrayCancellationErrorIsNotAFailure() async {
        let api = ScriptedRewardsAPI()
        let vm = make(api)
        await vm.fetchOverview()
        api.throwsCancellation = true
        await vm.fetchOverview()
        #expect(!vm.refreshFailed)
        #expect(vm.overview == sampleOverview())
    }

    // MARK: 晚到的响应

    @Test("操作之前就在路上的那次读取，晚到了也不能把页面改回操作之前的样子")
    func aSlowAnswerFromBeforeAnActionDoesNotUndoIt() async {
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview()), .success(sampleOverview()), .success(running()),
        ])
        let vm = make(api)
        await vm.fetchOverview()

        // 一次轮询发出去了还没回来……
        api.holdOverview.isOn = true
        let slow = Task { await vm.fetchOverview() }
        #expect(await eventually { api.holdOverview.count == 1 })
        api.holdOverview.isOn = false

        // ……这时用户点了运行，随后重新取到的是「正在运行」。
        await vm.run()
        #expect(vm.overview?.service.state == .running)

        // 那次迟到的、运行之前的「空闲」不能把页面改回去。
        api.holdOverview.release()
        await slow.value
        #expect(vm.overview?.service.state == .running)
    }

    // MARK: 轮询

    @Test("空闲时每 20 秒读一次：19999 毫秒时不读，到 20000 毫秒读")
    func readsEveryTwentySecondsWhenIdle() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(19_999))
        #expect(api.overviewCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.overviewCalls == 2 })
        vm.stop()
    }

    @Test("有任务在跑时每 4 秒读一次")
    func readsEveryFourSecondsWhileATaskIsRunning() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI(overviews: [.success(running())])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(3_999))
        #expect(api.overviewCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.overviewCalls == 2 })
        vm.stop()
    }

    @Test("任务启动中与停止中也算在忙，空闲才是 20 秒", arguments: [(ServiceState.starting, 4), (.stopping, 4), (.idle, 20)])
    func busyStatesAreReadMoreOften(state: ServiceState, seconds: Int) async {
        let vm = make(ScriptedRewardsAPI(overviews: [.success(sampleOverview(service: sampleService(state: state)))]))
        await vm.fetchOverview()
        #expect(vm.interval == .seconds(seconds))
    }

    @Test("任务一结束就改回 20 秒")
    func slowsDownOnceTheTaskIsOver() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI(overviews: [.success(running()), .success(sampleOverview())])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(4))
        #expect(await eventually { api.overviewCalls == 2 })
        #expect(await eventually { vm.interval == .seconds(20) })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(19))
        #expect(api.overviewCalls == 2)
        vm.stop()
    }

    @Test("离开页面就不再读")
    func stopsReadingWhenTheViewIsLeft() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.stop()
        await clock.advance(by: .seconds(60))
        #expect(api.overviewCalls == 1)
    }

    @Test("开始是幂等的：多次出现同一页只有一个轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(20))
        #expect(await eventually { api.overviewCalls == 2 })
        #expect(api.overviewCalls == 2)
        vm.stop()
    }

    @Test("进后台歇着，回前台立刻补读一次")
    func pausesInTheBackgroundAndCatchesUpInTheForeground() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.pause()
        await clock.advance(by: .seconds(60))
        #expect(api.overviewCalls == 1)
        vm.resume()
        #expect(await eventually { api.overviewCalls == 2 })
        vm.stop()
    }

    @Test("立即刷新并入已经在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        let vm = make(api, clock: clock)
        api.holdOverview.isOn = true
        vm.start()
        #expect(await eventually { api.holdOverview.count == 1 })
        let refresh = Task { await vm.refresh() }
        await Task.yield()
        api.holdOverview.release()
        await refresh.value
        #expect(api.overviewCalls == 1)
        vm.stop()
    }

    @Test("视图模型被释放后，轮询的计时器也撤掉")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI()
        weak var released: RewardsViewModel?
        do {
            let vm = make(api, clock: clock)
            released = vm
            vm.start()
            #expect(await eventually { api.overviewCalls == 1 })
            #expect(await clock.waitForSleepers(1))
        }
        #expect(await eventually { released == nil })
        #expect(await eventually { clock.sleeperCount == 0 })
        await clock.advance(by: .seconds(60))
        #expect(api.overviewCalls == 1)
    }

    // MARK: 立即运行

    @Test("连点两下立即运行只发一个请求；成功后弹一条提示，并立刻重读")
    func runOnceEvenWhenPressedTwice() async {
        let api = ScriptedRewardsAPI()
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        api.holdRun.isOn = true

        let first = Task { await vm.run() }
        #expect(await eventually { api.holdRun.count == 1 })
        #expect(vm.busy == .run)
        await vm.run()
        #expect(api.runCalls.count == 1)

        api.holdRun.release()
        await first.value
        #expect(api.runCalls == [nil])
        #expect(vm.busy == nil)
        #expect(toastMessages(toasts, .success) == ["已开始运行"])
        #expect(api.overviewCalls == 2)
    }

    @Test("只运行一个账号：带上它的序号，提示里写它的邮箱")
    func runsASingleAccount() async throws {
        let api = ScriptedRewardsAPI()
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        let target = try #require(vm.overview?.accounts.first)
        await vm.run(account: target)
        #expect(api.runCalls == [1])
        #expect(toastMessages(toasts, .success) == ["已开始运行 user1@example.test"])
    }

    @Test("服务器拒绝时弹出它的原话，按钮恢复，页面不重读")
    func theServerRefusesTheRun() async {
        let api = ScriptedRewardsAPI()
        api.runFailure = ApiError(status: 409, message: "账号有还没应用的变更，请先点「应用变更」")
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        await vm.run()
        #expect(toastMessages(toasts, .error) == ["账号有还没应用的变更，请先点「应用变更」"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.busy == nil)
        #expect(api.overviewCalls == 1)
    }

    // MARK: 停止

    @Test("停止：发出请求，弹提示，并立刻重读")
    func stopsTheRun() async {
        let api = ScriptedRewardsAPI(overviews: [.success(running()), .success(sampleOverview())])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        await vm.stopRun()
        #expect(api.stopCalls == 1)
        #expect(toastMessages(toasts, .success) == ["已发出停止指令"])
        #expect(vm.overview?.service.state == .idle)
    }

    @Test("停止失败：弹原话，不重读")
    func stopFailure() async {
        let api = ScriptedRewardsAPI(overviews: [.success(running())])
        api.stopFailure = ApiError(status: 502, message: "连不上 Rewards 服务，请确认容器正在运行")
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        await vm.stopRun()
        #expect(toastMessages(toasts, .error) == ["连不上 Rewards 服务，请确认容器正在运行"])
        #expect(api.overviewCalls == 1)
    }

    // MARK: 哪些按钮能点

    @Test("空闲、没有待应用的变更：可以运行，不提示应用")
    func idleCanRun() async {
        let vm = make(ScriptedRewardsAPI())
        await vm.fetchOverview()
        #expect(vm.canRun)
        #expect(vm.canRunOne)
        #expect(!vm.isPending)
        #expect(vm.canApply)
    }

    @Test("有任务在跑：不能再运行，也不能应用")
    func runningCannotRunOrApply() async {
        let vm = make(ScriptedRewardsAPI(overviews: [.success(running())]))
        await vm.fetchOverview()
        #expect(!vm.canRun)
        #expect(!vm.canRunOne)
        #expect(!vm.canApply)
    }

    @Test("有待应用的变更：不能运行，改成提示应用；整个账号都不能单独运行")
    func pendingCannotRunButCanApply() async {
        let vm = make(ScriptedRewardsAPI(overviews: [.success(sampleOverview(pendingApply: true))]))
        await vm.fetchOverview()
        #expect(vm.isPending)
        #expect(!vm.canRun)
        #expect(!vm.canRunOne)
        #expect(vm.canApply)
    }

    @Test("有待应用的变更又有任务在跑：要等任务结束才能应用")
    func pendingWhileRunningCannotApply() async {
        let overview = sampleOverview(service: sampleService(state: .running), pendingApply: true)
        let vm = make(ScriptedRewardsAPI(overviews: [.success(overview)]))
        await vm.fetchOverview()
        #expect(vm.isPending)
        #expect(!vm.canApply)
    }

    @Test("服务连不上：不能运行也不能应用")
    func disconnectedCannotRun() async {
        let overview = sampleOverview(
            service: sampleService(reachable: false, state: .unknown, uptimeSec: nil, error: "连不上"))
        let vm = make(ScriptedRewardsAPI(overviews: [.success(overview)]))
        await vm.fetchOverview()
        #expect(!vm.canRun)
        #expect(!vm.canApply)
    }

    @Test("服务自己说在关闭：和正在重启一样，不能运行，也不提示应用")
    func shuttingDownCountsAsRestarting() async {
        let overview = sampleOverview(service: sampleService(shuttingDown: true), pendingApply: true)
        let vm = make(ScriptedRewardsAPI(overviews: [.success(overview)]))
        await vm.fetchOverview()
        #expect(vm.isSettling)
        #expect(!vm.isPending)
        #expect(!vm.canRun)
    }

    // MARK: 应用变更

    @Test("应用变更：写「正在重启」，期间不能运行；服务回来且没有待应用的变更后恢复")
    func applyThenTheServiceComesBack() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview(pendingApply: true)),  // 点之前
            .success(sampleOverview(pendingApply: true)),  // 点之后马上重读：重启还没完成
            .success(sampleOverview()),  // 之后的轮询：服务回来了
        ])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        #expect(vm.isPending)

        await vm.apply()
        #expect(api.applyCalls == 1)
        #expect(toastMessages(toasts, .success) == ["正在重启服务，几秒后账号变更生效"])
        #expect(vm.restarting)
        #expect(vm.isSettling)
        #expect(!vm.canRun)
        #expect(!vm.isPending, "正在重启时不再提示「有变更还没生效」")
        #expect(vm.interval == .seconds(4), "重启期间读得勤一些")

        // 第一次读之后挂上的 20 秒计时器作废，换成 4 秒的轮询与 90 秒的耐心：三次睡眠开始过、还在睡的是后两个。
        #expect(await eventually { clock.startedSleeps == 3 && clock.sleeperCount == 2 })
        await clock.advance(by: .seconds(4))
        #expect(await eventually { api.overviewCalls == 3 })
        #expect(await eventually { !vm.restarting })
        #expect(vm.canRun)
        vm.stop()
    }

    @Test("等不到服务回来：90 秒后不再写「正在重启」，让人看到真实的状态")
    func theRestartRunsOutOfPatience() async {
        let clock = ManualClock()
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(pendingApply: true))])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.overviewCalls == 1 })
        await vm.apply()
        #expect(vm.restarting)
        #expect(await eventually { clock.startedSleeps == 3 && clock.sleeperCount == 2 })

        await clock.advance(by: .seconds(89))
        #expect(vm.restarting)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { !vm.restarting })
        #expect(vm.isPending, "耐心用完后如实显示：变更仍没生效")
        #expect(vm.interval == .seconds(20))
        vm.stop()
    }

    @Test("应用失败：弹服务器的原话，不进入重启")
    func applyFailure() async {
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(pendingApply: true))])
        api.applyFailure = ApiError(status: 409, message: "任务正在运行，请等它结束或先停止，再应用变更")
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        await vm.apply()
        #expect(toastMessages(toasts, .error) == ["任务正在运行，请等它结束或先停止，再应用变更"])
        #expect(!vm.restarting)
        #expect(vm.busy == nil)
        #expect(api.overviewCalls == 1)
    }

    @Test("别的操作在等服务器回应时，账号行上的「运行」也不能点；回应之后恢复")
    func accountRunWaitsForTheActionInFlight() async {
        let api = ScriptedRewardsAPI()
        let vm = make(api)
        await vm.fetchOverview()
        #expect(vm.canRunOne)
        api.holdRun.isOn = true
        let running = Task { await vm.run() }
        #expect(await eventually { api.holdRun.count == 1 })
        #expect(vm.busy == .run)
        #expect(!vm.canRunOne, "一个操作在路上，账号行上的按钮也要置灰")
        api.holdRun.release()
        await running.value
        #expect(vm.canRunOne)
    }

    @Test("同一刻只做一件事：应用在进行时，运行与停止都不发请求")
    func oneActionAtATime() async {
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(pendingApply: true))])
        let vm = make(api)
        await vm.fetchOverview()
        api.holdApply.isOn = true
        let applying = Task { await vm.apply() }
        #expect(await eventually { api.holdApply.count == 1 })
        #expect(vm.busy == .apply)
        await vm.run()
        await vm.stopRun()
        #expect(api.runCalls.isEmpty)
        #expect(api.stopCalls == 0)
        api.holdApply.release()
        await applying.value
    }
}
