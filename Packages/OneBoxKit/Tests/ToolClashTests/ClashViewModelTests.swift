import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolClash

/// 读取、轮询、流量速率与五个操作，逐条对应 Web 的 `ClashView.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ClashViewModelTests {
    private let moment = Date(timeIntervalSince1970: 1_796_722_215)

    private func make(
        _ api: ScriptedClashAPI, toasts: ToastCenter = ToastCenter(), clock: ManualClock = ManualClock()
    ) -> ClashViewModel {
        let moment = moment
        return ClashViewModel(context: clashContext(toasts: toasts), api: api, clock: clock, now: { moment })
    }

    // MARK: 第一次读之前与读失败

    @Test("读到之前什么都没有：没有状态、没有失败、没有时刻")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedClashAPI())
        #expect(vm.state == nil)
        #expect(vm.failure == nil)
        #expect(vm.updatedAt == nil)
    }

    @Test("读到后记下服务器给的状态与读到的时刻")
    func firstReadFillsTheState() async {
        let vm = make(ScriptedClashAPI())
        await vm.fetchState()
        #expect(vm.state == onlineState())
        #expect(vm.failure == nil)
        #expect(vm.updatedAt == moment)
    }

    @Test("第一次就失败：写下服务器的原话，没有状态；重试读到后清掉失败")
    func firstReadFailureThenRetry() async {
        let api = ScriptedClashAPI(states: [.failure(networkDown), .success(onlineState())])
        let vm = make(api)
        await vm.fetchState()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.state == nil)

        await vm.refresh()
        #expect(vm.failure == nil)
        #expect(vm.state == onlineState())
    }

    @Test("Clash 连不上不算读失败：这是状态里的 online=false，照常记进来")
    func offlineIsAStateNotAFailure() async {
        let down = offlineState(problem: "unreachable", message: "连不上")
        let vm = make(ScriptedClashAPI(states: [.success(down)]))
        await vm.fetchState()
        #expect(vm.state == down)
        #expect(vm.failure == nil)
        #expect(vm.live == nil)
        #expect(vm.down == down)
    }

    @Test("Clash 回来之后接着用：下一次读到在线的状态，就不再是离线")
    func comesBackOnline() async {
        let api = ScriptedClashAPI(states: [
            .success(offlineState(problem: "unreachable", message: "连不上")), .success(onlineState()),
        ])
        let vm = make(api)
        await vm.fetchState()
        await vm.fetchState()
        #expect(vm.down == nil)
        #expect(vm.live == onlineState())
    }

    @Test("之后某次读失败：留着上一次的内容并记下原因，下一次读到了就恢复")
    func laterFailureKeepsWhatItHasThenRecovers() async {
        let api = ScriptedClashAPI(states: [.success(onlineState()), .failure(networkDown), .success(onlineState())])
        let vm = make(api)
        await vm.fetchState()
        await vm.fetchState()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.state == onlineState(), "失败了旧内容照常显示")
        await vm.fetchState()
        #expect(vm.failure == nil)
    }

    @Test("读取被取消不算失败")
    func aCancelledReadIsNotAFailure() async {
        let api = ScriptedClashAPI(states: [.success(onlineState()), .success(onlineState())])
        let vm = make(api)
        await vm.fetchState()
        api.holdState.isOn = true
        let read = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        read.cancel()
        api.holdState.release()
        await read.value
        #expect(vm.failure == nil)
        #expect(vm.state == onlineState())
    }

    @Test("接口抛出 CancellationError 而任务并没有被取消：也不算失败，现有内容原样留着")
    func aStrayCancellationErrorIsNotAFailure() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()
        api.throwsCancellation = true
        await vm.fetchState()
        #expect(vm.failure == nil)
        #expect(vm.state == onlineState())
    }

    @Test("取消时网络层报的不是 CancellationError，也不算失败")
    func aCancelledReadReportedAsANetworkErrorIsNotAFailure() async {
        let api = ScriptedClashAPI(states: [.success(onlineState()), .success(onlineState(mode: "global"))])
        api.cancelledAs = networkDown
        let vm = make(api)
        await vm.fetchState()
        api.holdState.isOn = true
        let read = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        read.cancel()
        api.holdState.release()
        await read.value
        #expect(vm.failure == nil)
        #expect(vm.state == onlineState(), "被取消的这次读取不该留下任何痕迹")
    }

    // MARK: 晚到的响应

    @Test("选节点之前就在路上的那次读取，晚到了也不能把页面改回选之前的样子")
    func aReadOnItsWayBeforeAChoiceDoesNotUndoIt() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState()), .success(onlineState()), .success(stateWith(group: picker, now: hongKong)),
        ])
        let vm = make(api)
        await vm.fetchState()

        api.holdState.isOn = true
        let slow = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        api.holdState.isOn = false
        await vm.select(group: picker, node: hongKong)
        #expect(vm.group(named: picker)?.now == hongKong)

        api.holdState.release()
        await slow.value
        #expect(vm.group(named: picker)?.now == hongKong, "晚到的旧响应必须丢弃")
    }

    @Test("晚到的旧错误不能盖住新的成功")
    func aLateFailureDoesNotAccuseALaterSuccess() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState()), .failure(networkDown), .success(onlineState()),
        ])
        let vm = make(api)
        await vm.fetchState()

        api.holdState.isOn = true
        let slow = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        api.holdState.isOn = false
        await vm.select(group: picker, node: hongKong)

        api.holdState.release()
        await slow.value
        #expect(vm.failure == nil)
    }

    @Test("离开页面之后才到的响应不再改界面")
    func lateAnswerAfterStopIsDropped() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        api.holdState.isOn = true
        let read = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        vm.stop()
        api.holdState.release()
        await read.value
        #expect(vm.state == nil, "页面已经离开，这份结果不该再记进来")
    }

    // MARK: 轮询

    @Test("每三秒读一次：2999 毫秒时不读，到 3000 毫秒读")
    func readsEveryThreeSeconds() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.stateCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(2999))
        #expect(api.stateCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.stateCalls == 2 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(3))
        #expect(await eventually { api.stateCalls == 3 })
        vm.stop()
    }

    @Test("离开页面就不再读")
    func stopsReadingWhenTheViewIsLeft() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.stateCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.stop()
        await clock.advance(by: .seconds(10))
        #expect(api.stateCalls == 1)
    }

    @Test("开始是幂等的：多次出现同一页只有一个轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.stateCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(3))
        #expect(await eventually { api.stateCalls == 2 })
        #expect(api.stateCalls == 2)
        vm.stop()
    }

    @Test("进后台歇着，回前台立刻补读一次")
    func pausesInTheBackgroundAndCatchesUpInTheForeground() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.stateCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.pause()
        await clock.advance(by: .seconds(30))
        #expect(api.stateCalls == 1)
        vm.resume()
        #expect(await eventually { api.stateCalls == 2 })
        vm.stop()
    }

    @Test("立即刷新并入已经在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        let vm = make(api, clock: clock)
        api.holdState.isOn = true
        vm.start()
        #expect(await eventually { api.holdState.count == 1 })
        let refresh = Task { await vm.refresh() }
        await Task.yield()
        api.holdState.release()
        await refresh.value
        #expect(api.stateCalls == 1)
        vm.stop()
    }

    @Test("视图模型被释放后，轮询的计时器也撤掉（整个页面被换掉时不留下空转的循环）")
    func releasingTheModelEndsThePolling() async {
        let clock = ManualClock()
        let api = ScriptedClashAPI()
        weak var released: ClashViewModel?
        do {
            let vm = make(api, clock: clock)
            released = vm
            vm.start()
            #expect(await eventually { api.stateCalls == 1 })
            #expect(await clock.waitForSleepers(1))
        }
        #expect(await eventually { released == nil })
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    // MARK: 流量速率

    @Test("第一次读到之前没有速率，读到一次也没有；读到两次才算得出")
    func rateNeedsTwoReadings() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState(traffic: sampleTraffic(1_000_000, 1024, 5120))),
            .success(onlineState(traffic: sampleTraffic(1_003_000, 1024 + 3072, 5120 + 6144, connections: 5))),
        ])
        let vm = make(api)
        await vm.fetchState()
        #expect(vm.rate == nil)
        await vm.fetchState()
        #expect(vm.rate == ClashRate(up: 1024, down: 2048))
    }

    @Test("内核重启、累计从头数起：那一次的速率空着，下一次就恢复")
    func skipsTheReadingAfterAKernelRestart() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState(traffic: sampleTraffic(1_000_000, 9_000_000, 9_000_000))),
            .success(onlineState(traffic: sampleTraffic(1_003_000, 100, 100))),
            .success(onlineState(traffic: sampleTraffic(1_006_000, 100 + 3072, 100 + 3072))),
        ])
        let vm = make(api)
        await vm.fetchState()
        await vm.fetchState()
        #expect(vm.rate == nil)
        await vm.fetchState()
        #expect(vm.rate == ClashRate(up: 1024, down: 1024))
    }

    @Test("中间有一次读不到流量：隔着这段空档算的平均速率没有意义，先空着，再读到一次才恢复")
    func doesNotWorkARateAcrossAGap() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState(traffic: sampleTraffic(1_000_000, 1024, 5120))),
            .success(onlineState(traffic: nil)),
            .success(onlineState(traffic: sampleTraffic(1_009_000, 1024 + 9216, 5120 + 9216))),
            .success(onlineState(traffic: sampleTraffic(1_012_000, 1024 + 9216 + 3072, 5120 + 9216 + 3072))),
        ])
        let vm = make(api)
        await vm.fetchState()
        await vm.fetchState()
        #expect(vm.state?.stats(rate: vm.rate).isEmpty == true)
        await vm.fetchState()
        #expect(vm.rate == nil)
        await vm.fetchState()
        #expect(vm.rate == ClashRate(up: 1024, down: 1024))
    }

    @Test("被晚到而丢弃的响应不参与速率：它不能成为下一次的「上一次」")
    func aDroppedAnswerDoesNotFeedTheRate() async {
        let api = ScriptedClashAPI(states: [
            .success(onlineState(traffic: sampleTraffic(1_000_000, 0, 0))),
            .success(onlineState(traffic: sampleTraffic(1_500_000, 999_999, 999_999))),
            .success(onlineState(traffic: sampleTraffic(1_003_000, 3072, 3072))),
        ])
        let vm = make(api)
        await vm.fetchState()

        api.holdState.isOn = true
        let slow = Task { await vm.fetchState() }
        #expect(await eventually { api.holdState.count == 1 })
        api.holdState.isOn = false
        await vm.fetchState()
        #expect(vm.rate == ClashRate(up: 1024, down: 1024))

        api.holdState.release()
        await slow.value
        #expect(vm.rate == ClashRate(up: 1024, down: 1024), "迟到的那份（1_500_000）已被丢弃，速率仍是第三次读数算出的")
    }

    // MARK: 切换模式

    @Test("切换模式：请求一次、马上显示目标、重读、提示已切换")
    func switchingTheMode() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI(states: [.success(onlineState(mode: "rule")), .success(onlineState(mode: "global"))])
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        #expect(vm.displayedMode == "rule")

        api.holdMode.isOn = true
        let switching = Task { await vm.changeMode("global") }
        #expect(await eventually { api.holdMode.count == 1 })
        #expect(api.modeCalls == [.global])
        #expect(vm.displayedMode == "global", "服务器答应之前就按目标显示")
        #expect(vm.isLocked)

        api.holdMode.release()
        await switching.value
        #expect(vm.displayedMode == "global")
        #expect(vm.state?.visibleGroups.map(\.name) == ["GLOBAL"])
        #expect(toastMessages(toasts, .success) == ["已切换到全局模式"])
        #expect(!vm.isLocked)
    }

    @Test("服务器不答应：回到内核真实的模式，不说切成功了，弹服务器的原话")
    func aRefusedSwitchGoesBackToTheRealMode() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI(states: [.success(onlineState(mode: "rule"))])
        api.modeFailure = ApiError(status: 502, message: "连不上 Clash 的控制接口")
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        await vm.changeMode("direct")
        #expect(vm.displayedMode == "rule")
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == ["连不上 Clash 的控制接口"])
    }

    @Test("连点两下只请求一次，目标仍是第一次选的")
    func doesNotAskTwiceForTheSameThing() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()
        api.holdMode.isOn = true
        let first = Task { await vm.changeMode("global") }
        #expect(await eventually { api.holdMode.count == 1 })
        await vm.changeMode("direct")
        #expect(api.modeCalls == [.global])
        #expect(vm.displayedMode == "global")
        api.holdMode.release()
        await first.value
    }

    @Test("选的就是正在用的模式：什么都不请求")
    func asksForNothingWhenTheModeIsAlreadyInUse() async {
        let api = ScriptedClashAPI(states: [.success(onlineState(mode: "rule"))])
        let vm = make(api)
        await vm.fetchState()
        await vm.changeMode("rule")
        #expect(api.modeCalls.isEmpty)
        #expect(!vm.isLocked)
    }

    @Test("页面没提供的模式（script）不请求")
    func ignoresAModeThePageDoesNotOffer() async {
        // 当前不是规则模式：认不得的名字不能被悄悄当成某个已知模式去请求。
        let api = ScriptedClashAPI(states: [.success(onlineState(mode: "global"))])
        let vm = make(api)
        await vm.fetchState()
        await vm.changeMode("script")
        #expect(api.modeCalls.isEmpty)
        #expect(vm.displayedMode == "global")
    }

    @Test("内核在不认识的模式里：显示它原本的名字，一个都不选中")
    func anUnknownKernelModeIsShownAsItIs() async {
        let vm = make(ScriptedClashAPI(states: [.success(onlineState(mode: "script"))]))
        await vm.fetchState()
        #expect(vm.displayedMode == "script")
        #expect(vm.selectedMode == nil)
    }

    // MARK: 选节点

    @Test("选节点：连点两下只请求一次，重读之后提示已选择，解锁")
    func choosingANode() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI()
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        let readsBefore = api.stateCalls

        api.holdSelect.isOn = true
        let choosing = Task { await vm.select(group: failover, node: tokyo) }
        #expect(await eventually { api.holdSelect.count == 1 })
        await vm.select(group: failover, node: tokyo)
        #expect(api.selectCalls == [.init(group: failover, node: tokyo)])
        #expect(vm.selecting(in: failover) == tokyo)

        api.holdSelect.release()
        await choosing.value
        #expect(api.stateCalls == readsBefore + 1, "做完要重读一次")
        #expect(vm.selecting(in: failover) == nil)
        #expect(toastMessages(toasts, .success) == ["已选择「\(tokyo)」"])
        #expect(!vm.isLocked)
    }

    @Test("选完后显示内核实际选定的节点")
    func showsTheChoiceTheKernelSettledOn() async {
        let api = ScriptedClashAPI(states: [.success(onlineState()), .success(stateWith(group: picker, now: hongKong))])
        let vm = make(api)
        await vm.fetchState()
        await vm.select(group: picker, node: hongKong)
        #expect(vm.group(named: picker)?.now == hongKong)
    }

    @Test("服务器说「没有这个节点」多半是页面上的列表过期了：照样重读，弹原话，不说成功")
    func aRefusedChoiceStillReadsAgain() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI()
        api.selectFailure = ApiError(status: 404, message: "这个代理组里没有这个节点")
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        let readsBefore = api.stateCalls
        await vm.select(group: failover, node: tokyo)
        #expect(api.stateCalls == readsBefore + 1)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == ["这个代理组里没有这个节点"])
        #expect(vm.selecting(in: failover) == nil)
    }

    @Test("选节点的同时，页面上别的操作都做不了")
    func nothingElseWhileAChoiceIsBeingMade() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()
        api.holdSelect.isOn = true
        let choosing = Task { await vm.select(group: failover, node: tokyo) }
        #expect(await eventually { api.holdSelect.count == 1 })
        #expect(vm.isLocked)

        await vm.select(group: picker, node: hongKong)
        await vm.unpin(group: failover)
        await vm.test(group: picker)
        await vm.changeMode("global")
        await vm.refreshSubscription()
        #expect(api.selectCalls.count == 1)
        #expect(api.unpinCalls.isEmpty)
        #expect(api.testCalls.isEmpty)
        #expect(api.modeCalls.isEmpty)
        #expect(api.refreshCalls == 0)
        api.holdSelect.release()
        await choosing.value
    }

    @Test("两个组里有同名的节点：只有点的那个组在转圈")
    func onlyTheClickedGroupIsBusyWhenNamesRepeat() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()
        api.holdSelect.isOn = true
        let choosing = Task { await vm.select(group: picker, node: hongKong) }
        #expect(await eventually { api.holdSelect.count == 1 })
        #expect(vm.selecting(in: picker) == hongKong)
        #expect(vm.selecting(in: failover) == nil)
        api.holdSelect.release()
        await choosing.value
    }

    @Test("操作做完之后，要等重读到的内容显示出来才解锁")
    func staysLockedUntilTheReReadIsShown() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()

        api.holdState.isOn = true
        let choosing = Task { await vm.select(group: failover, node: tokyo) }
        #expect(await eventually { api.holdState.count == 1 })
        #expect(vm.isLocked, "请求已经答应了，但重读还没回来")

        api.holdState.release()
        await choosing.value
        #expect(!vm.isLocked)
    }

    // MARK: 取消固定

    @Test("取消固定：请求一次、重读、提示已取消固定")
    func lettingAPinnedNodeGo() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI(states: [
            .success(stateWith(group: failover, now: tokyo, fixed: tokyo)), .success(onlineState()),
        ])
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        #expect(vm.group(named: failover)?.isPinned == true)

        await vm.unpin(group: failover)
        #expect(api.unpinCalls == [failover])
        #expect(vm.group(named: failover)?.isPinned == false)
        #expect(toastMessages(toasts, .success) == ["已取消固定，「\(failover)」恢复自动选择"])
    }

    @Test("取消固定时按钮转圈的是对应的组与对应的动作")
    func busyOfAGroup() async {
        let api = ScriptedClashAPI()
        let vm = make(api)
        await vm.fetchState()
        api.holdUnpin.isOn = true
        let unpinning = Task { await vm.unpin(group: failover) }
        #expect(await eventually { api.holdUnpin.count == 1 })
        #expect(vm.busyKind(in: failover) == .unpin)
        #expect(vm.busyKind(in: picker) == nil)
        api.holdUnpin.release()
        await unpinning.value
        #expect(vm.busyKind(in: failover) == nil)
    }

    // MARK: 测速

    @Test("测速：请求一次、哪个组在测一目了然、重读、提示几个测通")
    func testingAGroup() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI()
        api.testResult = .success(ClashTestResult(total: 2, alive: 1))
        let vm = make(api, toasts: toasts)
        await vm.fetchState()

        api.holdTest.isOn = true
        let testing = Task { await vm.test(group: failover) }
        #expect(await eventually { api.holdTest.count == 1 })
        await vm.test(group: failover)
        #expect(api.testCalls == [failover])
        #expect(vm.busyKind(in: failover) == .test)
        #expect(vm.busyKind(in: picker) == nil)

        api.holdTest.release()
        await testing.value
        #expect(toastMessages(toasts, .success) == ["测速完成：2 个节点里 1 个测通"])
    }

    @Test("测速失败也要重读：全部超时时服务器回错误，但内核已把失败记进各节点的历史")
    func aFailedTestStillReadsAgain() async {
        let toasts = ToastCenter()
        let api = ScriptedClashAPI()
        api.testResult = .failure(ApiError(status: 502, message: "测速结束了，但这一组里没有任何节点测通"))
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        let readsBefore = api.stateCalls
        await vm.test(group: failover)
        #expect(api.stateCalls == readsBefore + 1)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == ["测速结束了，但这一组里没有任何节点测通"])
    }

    // MARK: 更新订阅

    private func subscribed() -> ScriptedClashAPI {
        ScriptedClashAPI(states: [.success(onlineState(subscription: sampleSubscription()))])
    }

    @Test("更新订阅：请求一次、按钮转圈、重读、提示拿到几个节点")
    func refreshingTheSubscription() async {
        let toasts = ToastCenter()
        let api = subscribed()
        api.refreshResult = .success(ClashSubscriptionResult(nodes: 15, updatedAt: "2026-11-22T09:30:00Z"))
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        let readsBefore = api.stateCalls

        api.holdRefresh.isOn = true
        let pulling = Task { await vm.refreshSubscription() }
        #expect(await eventually { api.holdRefresh.count == 1 })
        await vm.refreshSubscription()
        #expect(api.refreshCalls == 1)
        #expect(vm.isRefreshingSubscription)

        api.holdRefresh.release()
        await pulling.value
        #expect(api.stateCalls == readsBefore + 1)
        #expect(!vm.isRefreshingSubscription)
        #expect(toastMessages(toasts, .success) == ["订阅已更新，现在有 15 个节点"])
    }

    @Test("更新订阅时，页面上别的操作都做不了")
    func nothingElseWhileThePullIsRunning() async {
        let api = subscribed()
        let vm = make(api)
        await vm.fetchState()
        api.holdRefresh.isOn = true
        let pulling = Task { await vm.refreshSubscription() }
        #expect(await eventually { api.holdRefresh.count == 1 })
        await vm.test(group: failover)
        await vm.changeMode("global")
        #expect(api.testCalls.isEmpty)
        #expect(api.modeCalls.isEmpty)
        #expect(vm.isLocked)
        api.holdRefresh.release()
        await pulling.value
    }

    @Test("服务器拒绝时也重读（状态里有失败原因），不说成功，弹服务器的原话")
    func aRefusedPullStillReadsAgain() async {
        let toasts = ToastCenter()
        let api = subscribed()
        api.refreshResult = .failure(ApiError(status: 502, message: "订阅服务器说没有权限（HTTP 403）"))
        let vm = make(api, toasts: toasts)
        await vm.fetchState()
        let readsBefore = api.stateCalls
        await vm.refreshSubscription()
        #expect(api.stateCalls == readsBefore + 1)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == ["订阅服务器说没有权限（HTTP 403）"])
    }

    // MARK: 取数据的辅助

    @Test("按名字找组；找不到（组被去掉了、或 Clash 暂时连不上）返回 nil")
    func findsAGroupByName() async {
        let vm = make(
            ScriptedClashAPI(states: [.success(onlineState()), .success(offlineState(problem: "failed", message: ""))]))
        await vm.fetchState()
        #expect(vm.group(named: picker)?.name == picker)
        #expect(vm.group(named: "不存在") == nil)
        await vm.fetchState()
        #expect(vm.group(named: picker) == nil)
    }
}
