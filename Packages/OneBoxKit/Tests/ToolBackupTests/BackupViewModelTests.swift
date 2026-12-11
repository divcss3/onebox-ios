import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolBackup

/// 读取、授权、立即备份、断开与轮询节奏，逐条对应 Web 的 `BackupView.test.ts`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackupViewModelTests {
    private func make(
        _ api: ScriptedBackupAPI, toasts: ToastCenter = ToastCenter(), pasteboard: FakePasteboard = FakePasteboard(),
        clock: ManualClock = ManualClock()
    ) -> BackupViewModel {
        BackupViewModel(context: backupContext(toasts: toasts), api: api, pasteboard: pasteboard, clock: clock)
    }

    // MARK: 读取

    @Test("第一次读到之前是「正在加载」，读到后是服务器给的状态")
    func firstReadFillsTheStatus() async {
        let vm = make(ScriptedBackupAPI())
        #expect(vm.listState.isLoading)
        await vm.fetchStatus()
        #expect(vm.status == sampleStatus())
        #expect(!vm.refreshFailed)
    }

    @Test("第一次就失败：进入失败态并带服务器的原话；点重试先回到加载中，再读到内容")
    func firstReadFailureThenRetry() async {
        let api = ScriptedBackupAPI(statuses: [
            .failure(ApiError(status: 500, message: "备份服务暂时读不出状态")), .success(sampleStatus()),
        ])
        let vm = make(api)
        await vm.fetchStatus()
        #expect(vm.listState.failureMessage == "备份服务暂时读不出状态")
        #expect(vm.status == nil)

        api.holdStatus = true
        let retry = Task { await vm.retry() }
        #expect(await eventually { api.heldStatusCount == 1 })
        #expect(vm.listState.isLoading, "重试时要回到「正在加载…」")
        api.releaseStatus()
        await retry.value
        #expect(vm.status == sampleStatus())
    }

    @Test("之后某次刷新失败：留着上一次的内容并提示，下一次读到了就恢复")
    func laterFailureKeepsWhatItHasThenRecovers() async {
        let api = ScriptedBackupAPI(statuses: [
            .success(sampleStatus()), .failure(ApiError(status: 0, message: "网络连接失败")),
            .success(sampleStatus(running: true)),
        ])
        let vm = make(api)
        await vm.fetchStatus()
        await vm.fetchStatus()
        #expect(vm.refreshFailed)
        #expect(vm.status == sampleStatus(), "失败了旧内容照常显示")
        await vm.fetchStatus()
        #expect(!vm.refreshFailed)
        #expect(vm.status?.running == true)
    }

    @Test("操作之前发出的慢响应，不能把操作做完的页面改回旧样子")
    func slowAnswerFromBeforeAnActionDoesNotUndoIt() async {
        let api = ScriptedBackupAPI(statuses: [
            .success(sampleStatus()), .success(sampleStatus()), .success(sampleStatus(running: true)),
        ])
        let vm = make(api)
        await vm.fetchStatus()

        api.holdStatus = true
        let slow = Task { await vm.fetchStatus() }
        #expect(await eventually { api.heldStatusCount == 1 })
        api.holdStatus = false
        await vm.run()
        #expect(vm.status?.running == true)

        api.releaseStatus()
        await slow.value
        #expect(vm.status?.running == true, "晚到的旧响应必须丢弃")
    }

    @Test("离开页面之后才到的响应不再改界面")
    func lateAnswerAfterStopIsDropped() async {
        let api = ScriptedBackupAPI()
        let vm = make(api)
        api.holdStatus = true
        let read = Task { await vm.fetchStatus() }
        #expect(await eventually { api.heldStatusCount == 1 })
        vm.stop()
        api.releaseStatus()
        await read.value
        #expect(vm.listState.isLoading, "页面已经离开，这份结果不该再记进来")
    }

    @Test("读取被取消不算刷新失败")
    func aCancelledReadIsNotAFailure() async {
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus()), .success(sampleStatus())])
        let vm = make(api)
        await vm.fetchStatus()
        api.holdStatus = true
        let read = Task { await vm.fetchStatus() }
        #expect(await eventually { api.heldStatusCount == 1 })
        read.cancel()
        api.releaseStatus()
        await read.value
        #expect(!vm.refreshFailed)
        #expect(vm.status == sampleStatus())
    }

    @Test("取消时网络层报的不是 CancellationError，也不算刷新失败")
    func aCancelledReadReportedAsANetworkErrorIsNotAFailure() async {
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus()), .success(sampleStatus(running: true))])
        api.cancelledAs = ApiError(status: 0, message: "网络连接失败")
        let vm = make(api)
        await vm.fetchStatus()
        api.holdStatus = true
        let read = Task { await vm.fetchStatus() }
        #expect(await eventually { api.heldStatusCount == 1 })
        read.cancel()
        api.releaseStatus()
        await read.value
        #expect(!vm.refreshFailed)
        #expect(vm.status == sampleStatus(), "被取消的这次读取不该留下任何痕迹")
    }

    @Test("下拉刷新并入已经在跑的那次读取，不多发一个请求")
    func refreshJoinsTheReadInFlight() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI()
        let vm = make(api, clock: clock)
        api.holdStatus = true
        vm.start()
        #expect(await eventually { api.heldStatusCount == 1 })
        let refresh = Task { await vm.refresh() }
        await Task.yield()
        api.releaseStatus()
        await refresh.value
        #expect(api.statusCalls == 1)
        #expect(vm.status == sampleStatus())
        vm.stop()
    }

    @Test("没在轮询时，刷新直接读一次")
    func refreshWithoutPollingReadsOnce() async {
        let api = ScriptedBackupAPI()
        let vm = make(api)
        await vm.refresh()
        #expect(api.statusCalls == 1)
        #expect(vm.status == sampleStatus())
    }

    // MARK: 连接 Google Drive

    @Test("点连接：授权码马上显示，不等服务器再答一遍")
    func connectShowsTheCodeAtOnce() async {
        let api = ScriptedBackupAPI(statuses: [
            .success(unconnectedStatus()), .success(unconnectedStatus(authorization: pendingAuthorization())),
        ])
        api.authorizeResult = .success(pendingAuthorization(code: "WXYZ-2468"))
        let vm = make(api)
        await vm.fetchStatus()

        api.holdStatus = true
        let connect = Task { await vm.connect() }
        #expect(await eventually { api.heldStatusCount == 1 })
        #expect(vm.status?.authorization?.userCode == "WXYZ-2468", "授权码要马上显示")
        api.releaseStatus()
        await connect.value
        #expect(api.authorizeCalls == 1)
        #expect(api.statusCalls == 2, "操作之后要再读一次")
        #expect(vm.status?.authorization?.isPending == true)
    }

    @Test("连点两下只发起一次授权")
    func connectOncePerPress() async {
        let api = ScriptedBackupAPI(statuses: [.success(unconnectedStatus())])
        let vm = make(api)
        await vm.fetchStatus()
        api.holdAuthorize = true
        let first = Task { await vm.connect() }
        #expect(await eventually { api.heldAuthorizeCount == 1 })
        let second = Task { await vm.connect() }
        await second.value
        #expect(api.authorizeCalls == 1)
        api.releaseAuthorize()
        await first.value
        #expect(api.authorizeCalls == 1)
        #expect(vm.busy == nil)
    }

    @Test("Google 拒绝时页面保持原样，按钮回来，原话由提示说出来")
    func refusedAuthorizationLeavesThePageAlone() async {
        let api = ScriptedBackupAPI(statuses: [.success(unconnectedStatus())])
        api.authorizeResult = .failure(ApiError(status: 502, message: "向 Google 申请授权码失败：网络不通"))
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()
        let before = vm.status

        await vm.connect()

        #expect(toastMessages(toasts, .error) == ["向 Google 申请授权码失败：网络不通"])
        #expect(vm.busy == nil)
        #expect(vm.status == before)
        #expect(api.statusCalls == 1, "失败了不用再读")
    }

    @Test("管理员在 Google 那边同意之后：说一声「已连接」，且只说一次")
    func approvalIsNoticed() async {
        let api = ScriptedBackupAPI(statuses: [
            .success(unconnectedStatus(authorization: pendingAuthorization())), .success(sampleStatus()),
            .success(sampleStatus()),
        ])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()
        #expect(toastMessages(toasts, .success).isEmpty)
        await vm.fetchStatus()
        #expect(toastMessages(toasts, .success) == ["已连接 Google Drive"])
        await vm.fetchStatus()
        #expect(toastMessages(toasts, .success) == ["已连接 Google Drive"], "只在刚连上的那一次说")
    }

    @Test("授权码过期、没连上时不说「已连接」")
    func noApprovalNoticeWithoutApproval() async {
        let api = ScriptedBackupAPI(statuses: [
            .success(unconnectedStatus(authorization: pendingAuthorization())),
            .success(unconnectedStatus(authorization: pendingAuthorization())), .success(unconnectedStatus()),
        ])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()
        await vm.fetchStatus()
        await vm.fetchStatus()
        #expect(toastMessages(toasts, .success).isEmpty)
    }

    @Test("复制授权码：写进剪贴板并提示")
    func copyCode() {
        let toasts = ToastCenter()
        let pasteboard = FakePasteboard()
        let vm = make(ScriptedBackupAPI(), toasts: toasts, pasteboard: pasteboard)
        vm.copyCode("ABCD-EFGH")
        #expect(pasteboard.string == "ABCD-EFGH")
        #expect(toastMessages(toasts, .success) == ["已复制授权码"])
    }

    @Test("系统不让写剪贴板时也要说一声，不能假装成功")
    func copyCodeRefused() {
        let toasts = ToastCenter()
        let pasteboard = FakePasteboard()
        pasteboard.refuses = true
        let vm = make(ScriptedBackupAPI(), toasts: toasts, pasteboard: pasteboard)
        vm.copyCode("ABCD-EFGH")
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == [Clipboard.refusedMessage])
    }

    // MARK: 立即备份

    @Test("连点两下只发起一次备份，之后再读一次状态")
    func runOncePerPress() async {
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus()), .success(sampleStatus(running: true))])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()
        api.holdRun = true
        let first = Task { await vm.run() }
        #expect(await eventually { api.heldRunCount == 1 })
        let second = Task { await vm.run() }
        await second.value
        #expect(api.runCalls == 1)
        api.releaseRun()
        await first.value
        #expect(api.runCalls == 1)
        #expect(api.statusCalls == 2, "操作之后要再读一次")
        #expect(toastMessages(toasts, .success) == ["已开始备份"])
    }

    @Test("发起之后马上显示「正在备份」，不等服务器再答")
    func runShowsRunningAtOnce() async {
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus()), .success(sampleStatus(running: true))])
        let vm = make(api)
        await vm.fetchStatus()
        api.holdStatus = true
        let run = Task { await vm.run() }
        #expect(await eventually { api.heldStatusCount == 1 })
        #expect(vm.status?.running == true)
        #expect(vm.status?.nextRunAt == nil, "正在备份时不许诺下一次")
        api.releaseStatus()
        await run.value
    }

    @Test("服务器拒绝时不改页面，按钮回来，原话由提示说出来")
    func refusedRunLeavesThePageAlone() async {
        let api = ScriptedBackupAPI()
        api.runFailure = ApiError(status: 409, message: "已经有一次备份在进行")
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()

        await vm.run()

        #expect(toastMessages(toasts, .error) == ["已经有一次备份在进行"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.status?.running == false)
        #expect(vm.busy == nil)
        #expect(api.statusCalls == 1)
    }

    @Test("一件操作还在等回应时，别的操作都发不出去")
    func oneActionAtATime() async {
        let api = ScriptedBackupAPI()
        let vm = make(api)
        await vm.fetchStatus()
        #expect(vm.canRun)
        api.holdAuthorize = true
        let connect = Task { await vm.connect() }
        #expect(await eventually { vm.busy == .connect })
        #expect(!vm.canRun)

        await vm.run()
        await vm.disconnect()
        #expect(api.runCalls == 0)
        #expect(api.disconnectCalls == 0)

        api.releaseAuthorize()
        await connect.value
        #expect(vm.canRun)
    }

    @Test("能不能点「立即备份」：配齐、没在跑、没别的操作")
    func canRun() async {
        let vm = make(
            ScriptedBackupAPI(statuses: [.success(unconnectedStatus()), .success(sampleStatus(running: true))]))
        #expect(!vm.canRun, "还没读到状态时不能点")
        await vm.fetchStatus()
        #expect(!vm.canRun, "没配齐不能点")
        await vm.fetchStatus()
        #expect(!vm.canRun, "正在备份时不能点")
    }

    // MARK: 断开

    @Test("断开：只发一次请求，说一声，再读状态")
    func disconnectOnce() async {
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus()), .success(unconnectedStatus())])
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()

        await vm.disconnect()

        #expect(api.disconnectCalls == 1)
        #expect(toastMessages(toasts, .success) == ["已断开 Google Drive"])
        #expect(api.statusCalls == 2)
        #expect(vm.status?.setup.authorized == false)
        #expect(vm.busy == nil)
    }

    @Test("断开失败：不说「已断开」，按钮回来，原话由提示说出来")
    func disconnectFailure() async {
        let api = ScriptedBackupAPI()
        api.disconnectFailure = ApiError(status: 500, message: "服务器内部错误")
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.fetchStatus()

        await vm.disconnect()

        #expect(toastMessages(toasts, .error) == ["服务器内部错误"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.busy == nil)
        #expect(api.statusCalls == 1)
    }

    // MARK: 轮询的节奏

    @Test("平时每 30 秒读一次")
    func idlePollsEveryThirtySeconds() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(29))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("备份在跑时每 3 秒读一次")
    func runningPollsEveryThreeSeconds() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus(running: true))])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .milliseconds(2900))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .milliseconds(100))
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("在等管理员输入授权码时也每 3 秒读一次")
    func waitingForApprovalPollsEveryThreeSeconds() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI(statuses: [.success(unconnectedStatus(authorization: pendingAuthorization()))])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .milliseconds(2900))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .milliseconds(100))
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("备份结束后节奏回到每 30 秒")
    func intervalFollowsTheStatus() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI(statuses: [.success(sampleStatus(running: true)), .success(sampleStatus())])
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(3))
        #expect(await eventually { api.statusCalls == 2 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(29))
        #expect(api.statusCalls == 2, "备份结束了，不该再每 3 秒读")
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.statusCalls == 3 })
        vm.stop()
    }

    @Test("在后台歇着，回到前台立刻补读一次")
    func pausesInTheBackgroundAndCatchesUpOnReturn() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.pause()
        await clock.advance(by: .seconds(120))
        #expect(api.statusCalls == 1, "后台不该读")
        vm.resume()
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("重复开始不会多开一路轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI()
        let vm = make(api, clock: clock)
        vm.start()
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(api.statusCalls == 1)
        #expect(clock.sleeperCount == 1)
        vm.stop()
    }

    @Test("离开页面撤掉计时器，再回来能重新开始")
    func stopThenStartAgain() async {
        let clock = ManualClock()
        let api = ScriptedBackupAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        vm.stop()
        #expect(await eventually { clock.sleeperCount == 0 })
        vm.start()
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }
}
