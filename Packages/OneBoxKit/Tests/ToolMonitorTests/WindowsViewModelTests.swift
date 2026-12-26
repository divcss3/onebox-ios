import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// Windows 视图模型的读取、范围切换、轮询与视图模型代理，逐条对应 Web 的 `WindowsMonitor.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WindowsViewModelTests {
    private let zone = TimeZone(identifier: "Asia/Shanghai")!

    private func make(_ api: ScriptedWindowsAPI, clock: ManualClock = ManualClock()) -> WindowsViewModel {
        WindowsViewModel(api: api, clock: clock, timeZone: zone)
    }

    @Test("第一次读之前：没有状态、没有曲线，主机名用主力机兜底")
    func nothingBeforeTheFirstRead() {
        let vm = make(ScriptedWindowsAPI())
        #expect(vm.status == nil)
        #expect(!vm.hasStatus)
        #expect(vm.snapshot == nil)
        #expect(!vm.online)
        #expect(!vm.everConnected)
        #expect(vm.hostname == "主力机")
        #expect(!vm.hasHistory)
        #expect(vm.failure == "")
        #expect(vm.labels.isEmpty)
        #expect(vm.trends.isEmpty)
    }

    @Test("第一次读：状态与历史都到位，在线与已连接都为真")
    func firstRead() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.load()
        #expect(vm.status == makeWindowsStatus())
        #expect(vm.hasStatus)
        #expect(vm.snapshot == sampleWindowsSnapshot)
        #expect(vm.online)
        #expect(vm.everConnected)
        #expect(vm.hostname == "DEV-PC")
        #expect(vm.hasHistory)
        #expect(vm.failure == "")
        #expect(api.historyRequests == [.init(range: .live, since: nil)])
        #expect(vm.labels.count == 300)
        #expect(vm.trends.count == 4)
    }

    @Test("离线但有最后一份读数：online 为假、everConnected 为真、主机名仍是 DEV-PC")
    func offlineWithLastReading() async {
        let api = ScriptedWindowsAPI()
        api.statusAnswer = .success(makeWindowsStatus(online: false))
        let vm = make(api)
        await vm.load()
        #expect(!vm.online)
        #expect(vm.everConnected)
        #expect(vm.hostname == "DEV-PC")
        #expect(vm.snapshot == sampleWindowsSnapshot)
    }

    @Test("从没上报：没有读数、没有在线、主机名用状态里的 name")
    func neverReported() async {
        let api = ScriptedWindowsAPI()
        api.statusAnswer = .success(
            makeWindowsStatus(online: false, name: "主力机", lastSeen: 0, agentVersion: "", snapshot: nil))
        let vm = make(api)
        await vm.load()
        #expect(vm.hasStatus)
        #expect(!vm.online)
        #expect(!vm.everConnected)
        #expect(vm.snapshot == nil)
        #expect(vm.hostname == "主力机")
    }

    @Test("第一次读失败写下服务器的原话；之后再读到就清掉")
    func firstFailureThenRecovery() async {
        let api = ScriptedWindowsAPI()
        api.statusAnswer = .failure(networkDown)
        let vm = make(api)
        await vm.load()
        #expect(vm.failure == "网络连接失败，请检查网络后重试")
        #expect(vm.status == nil)

        api.statusAnswer = .success(makeWindowsStatus())
        await vm.refresh()
        #expect(vm.failure == "")
        #expect(vm.status == makeWindowsStatus())
    }

    @Test("之后某次读失败：保留旧状态并记下原因")
    func laterFailureKeepsOldStatus() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.load()

        api.statusAnswer = .failure(ApiError(status: 502, message: "服务暂时不可用（HTTP 502）"))
        api.historyAnswer = { _, _ in .failure(ApiError(status: 502, message: "服务暂时不可用（HTTP 502）")) }
        await vm.load()
        #expect(vm.failure == "服务暂时不可用（HTTP 502）")
        #expect(vm.status == makeWindowsStatus())
        #expect(vm.hasHistory)
    }

    @Test("第一次要整段实时历史，之后只要比最后一个点更新的")
    func asksOnlyForNewerHistory() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.load()
        api.historyAnswer = { range, _ in
            .success(makeHistory(range, now: monitorNow + 1, count: 1, cpu: { _ in 40 }))
        }
        await vm.load()
        #expect(
            api.historyRequests == [
                .init(range: .live, since: nil),
                .init(range: .live, since: monitorNow),
            ])
    }

    @Test("换到更长的范围：立刻作废旧曲线，按新范围整段重取")
    func selectRange() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.load()

        let reload = vm.select(.hour)
        #expect(vm.range == .hour)
        #expect(!vm.hasHistory)
        #expect(vm.trends.isEmpty)
        await reload.value
        #expect(api.historyRequests.last == .init(range: .hour, since: nil))
        #expect(vm.labels.count == 360)
    }

    @Test("选中已经在看的范围什么都不做")
    func selectSameRangeDoesNothing() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.load()
        await vm.select(.live).value
        #expect(api.historyRequests.count == 1)
        #expect(vm.hasHistory)
    }

    @Test("请求在途时换了范围：旧范围的答案丢掉，按新范围再问")
    func lateAnswerForOldRangeIsDropped() async {
        let api = ScriptedWindowsAPI()
        api.holdHistory.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.historyRequests.count == 1 })

        let reload = vm.select(.hour)
        api.holdHistory.releaseFirst()
        #expect(await eventually { api.historyRequests.count == 2 })
        api.holdHistory.isOn = false
        api.holdHistory.release()
        await reload.value

        #expect(api.historyRequests == [.init(range: .live, since: nil), .init(range: .hour, since: nil)])
        #expect(vm.labels.count == 360)
        vm.stop()
    }

    @Test("什么都没变的一轮不重算图；横轴换格才重算")
    func unchangedRoundDoesNotRebuildChart() async {
        let api = ScriptedWindowsAPI()
        let vm = make(api)
        await vm.select(.day).value
        #expect(vm.chartBuilds == 1)

        api.historyAnswer = { _, _ in
            .success(History(range: "24h", step: 60, now: monitorNow + 1, points: []))
        }
        await vm.load()
        #expect(vm.chartBuilds == 1)

        api.historyAnswer = { _, _ in
            .success(History(range: "24h", step: 60, now: monitorNow + 60, points: []))
        }
        await vm.load()
        #expect(vm.chartBuilds == 2)
    }

    @Test("每秒读一次；停在 999 毫秒不读，到 1000 毫秒读第二次")
    func pollsEverySecond() async {
        let clock = ManualClock()
        let api = ScriptedWindowsAPI()
        let vm = make(api, clock: clock)
        vm.start()
        #expect(await eventually { api.statusCalls == 1 && api.historyRequests.count == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .milliseconds(999))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("activate 第一次启动，deactivate 暂停，再 activate 立刻补读一次")
    func activateDeactivateResume() async {
        let clock = ManualClock()
        let api = ScriptedWindowsAPI()
        let vm = make(api, clock: clock)
        vm.activate()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        vm.deactivate()
        await clock.advance(by: .seconds(30))
        #expect(api.statusCalls == 1)

        vm.activate()
        #expect(await eventually { api.statusCalls == 2 })
        vm.stop()
    }

    @Test("下拉刷新并入正在跑的那一次：不会多发请求")
    func refreshJoinsRunInFlight() async {
        let api = ScriptedWindowsAPI()
        api.holdStatus.isOn = true
        let vm = make(api)
        vm.start()
        #expect(await eventually { api.holdStatus.count == 1 })

        let refresh = Task { await vm.refresh() }
        for _ in 0..<20 { await Task.yield() }
        api.holdStatus.release()
        await refresh.value

        #expect(api.statusCalls == 1)
        vm.stop()
    }

    @Test("Windows 插座按 device=windows 读取状态、功率与用电量")
    func windowsMeterForwardsDevice() async {
        let api = ScriptedMeterAPI()
        let vm = MeterViewModel(api: api, device: .windows)
        await vm.loadStatus()
        await vm.loadUsage()
        #expect(api.statusDevices == [.windows])
        #expect(api.powerDevices == [.windows])
        #expect(api.usageDevices == [.windows])
        #expect(vm.status == makeMeterStatus())
    }
}

/// Windows 电源视图模型：确认、单飞、失败提示与成功提示，对应 Web 的 `WindowsPowerButton.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WindowsPowerViewModelTests {
    private func make(_ api: ScriptedWindowsAPI, toasts: ToastCenter) -> WindowsPowerViewModel {
        WindowsPowerViewModel(api: api, context: monitorContext(toasts: toasts))
    }

    @Test("没发请求时什么都没有")
    func idle() {
        let vm = make(ScriptedWindowsAPI(), toasts: ToastCenter())
        #expect(vm.sending == nil)
        #expect(vm.pending == nil)
    }

    @Test("选中只记在 pending，确认才发；成功收下返回 true 并弹提示")
    func confirmFlow() async {
        let api = ScriptedWindowsAPI()
        api.holdPower.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        vm.choose(.shutdown)
        #expect(vm.pending == .shutdown)
        #expect(api.powerRequests.isEmpty)

        let sent = Task { await vm.confirm(.shutdown) }
        #expect(await eventually { api.holdPower.count == 1 })
        #expect(vm.pending == nil)
        #expect(vm.sending == .shutdown)
        #expect(api.powerRequests == [.shutdown])

        api.holdPower.isOn = false
        api.holdPower.release()
        let accepted = await sent.value
        #expect(accepted)
        #expect(vm.sending == nil)
        #expect(toastMessages(toasts, .success) == [WindowsPowerPresentation.sent(.shutdown)])
        #expect(toastMessages(toasts, .error).isEmpty)
    }

    @Test("取消清除 pending，不发请求")
    func cancelClearsPending() {
        let api = ScriptedWindowsAPI()
        let vm = make(api, toasts: ToastCenter())
        vm.choose(.reboot)
        vm.cancelPending()
        #expect(vm.pending == nil)
        #expect(api.powerRequests.isEmpty)
    }

    @Test("发送中再选动作或被再请求都被忽略：同一刻只发一个")
    func singleFlight() async {
        let api = ScriptedWindowsAPI()
        api.holdPower.isOn = true
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let first = Task { await vm.request(.wake) }
        #expect(await eventually { api.holdPower.count == 1 })

        vm.choose(.reboot)
        #expect(vm.pending == nil)
        let second = await vm.request(.shutdown)
        #expect(!second)
        #expect(api.powerRequests == [.wake])

        api.holdPower.isOn = false
        api.holdPower.release()
        let accepted = await first.value
        #expect(accepted)
        #expect(toastMessages(toasts, .success) == [WindowsPowerPresentation.sent(.wake)])
    }

    @Test("每个动作都提示已发出", arguments: WindowsPowerAction.allCases)
    func successToast(action: WindowsPowerAction) async {
        let api = ScriptedWindowsAPI()
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let accepted = await vm.request(action)
        #expect(accepted)
        #expect(api.powerRequests == [action])
        #expect(toastMessages(toasts, .success) == [WindowsPowerPresentation.sent(action)])
        #expect(toastMessages(toasts, .error).isEmpty)
        #expect(vm.sending == nil)
    }

    @Test("被拒绝：弹服务器的原话并返回 false，不能同时说成功")
    func refusalShowsServerWords() async {
        let refusal = ApiError(status: 409, message: "Windows 不在线，只能尝试网络唤醒")
        let api = ScriptedWindowsAPI()
        api.powerAnswer = { _ in .failure(refusal) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let accepted = await vm.request(.reboot)
        #expect(!accepted)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == [refusal.message])
        #expect(vm.sending == nil)
    }

    @Test("已有的待领命令不阻止 ViewModel 请求：由服务器回 409，界面把原话弹出来")
    func backendPendingRefusal() async {
        let refusal = ApiError(status: 409, message: "上一个请求还在等待 Windows 领取")
        let api = ScriptedWindowsAPI()
        api.powerAnswer = { _ in .failure(refusal) }
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        let accepted = await vm.request(.shutdown)
        #expect(!accepted)
        #expect(toastMessages(toasts, .error) == [refusal.message])
    }
}
