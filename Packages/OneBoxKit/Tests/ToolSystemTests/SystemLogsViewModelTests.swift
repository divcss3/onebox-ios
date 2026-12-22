import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 「日志」页的读取、筛选、自动刷新、复制与晚到答案作废，逐条对应 Web 的 `LogPanel.test.ts`。
/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SystemLogsViewModelTests {
    private func make(
        _ api: ScriptedSystemAPI, clock: ManualClock = ManualClock(),
        pasteboard: any PasteboardWriting = FakePasteboard(), toasts: ToastCenter = ToastCenter()
    ) -> SystemLogsViewModel {
        SystemLogsViewModel(
            context: systemContext(toasts: toasts), api: api, clock: clock, pasteboard: pasteboard)
    }

    @Test("读到之前是「正在加载」，没有请求；start 后先按默认条件读一次")
    func loadsDefaultsOnStart() async {
        let entry = logEntry("2026-12-22T08:00:00Z", message: "onebox started")
        let api = ScriptedSystemAPI(logs: [.value(logsPayload([entry]))])
        let model = make(api)
        #expect(model.state.isLoading)
        #expect(api.logsCalls.isEmpty)

        model.start()
        #expect(await eventually { api.logsCalls.count == 1 })
        #expect(api.logsCalls.first == SystemLogsQuery())
        #expect(await eventually { model.entries == [entry] })
        #expect(!model.isLoading)
        model.stop()
    }

    @Test("筛选条件一变就按新条件重读，旧的筛选立刻换成加载中")
    func changingFiltersReloads() async {
        let api = ScriptedSystemAPI(logs: [.value(emptyLogs), .value(emptyLogs), .value(emptyLogs), .value(emptyLogs)])
        let model = make(api)
        await model.refresh()

        await model.select(unit: .mihomo)
        #expect(api.logsCalls.last?.unit == .mihomo)
        await model.select(range: .h24)
        #expect(api.logsCalls.last?.range == .h24)
        await model.select(lines: 1000)
        #expect(api.logsCalls.last?.lines == 1000)
        await model.select(level: .error)
        #expect(api.logsCalls.last?.level == .error)
        #expect(api.logsCalls.count == 5)
    }

    @Test("关键词在提交或刷新时才作为条件，去掉首尾空白")
    func keywordIsTrimmedOnRefresh() async {
        let api = ScriptedSystemAPI(logs: [.value(emptyLogs), .value(emptyLogs)])
        let model = make(api)
        model.keyword = "  auth failed  "
        await model.refresh()
        #expect(api.logsCalls.last?.keyword == "auth failed")
        #expect(model.keyword == "  auth failed  ", "输入框里的草稿不被改写")
        await model.refresh()
        #expect(api.logsCalls.last?.keyword == "auth failed")
        #expect(api.logsCalls.count == 2)
    }

    @Test("第一次就失败：写下服务器的原话；重试读到后清掉失败")
    func firstFailureThenRetry() async {
        let api = ScriptedSystemAPI(logs: [
            .failure(ApiError(status: 502, message: "读取日志失败")),
            .value(logsPayload([logEntry("2026-12-22T08:00:00Z", message: "onebox started")])),
        ])
        let model = make(api)
        await model.refresh()
        #expect(model.state.failureMessage == "读取日志失败")

        await model.retry()
        #expect(model.state.failureMessage == nil)
        #expect(model.entries.count == 1)
    }

    @Test("已经有日志时刷新失败：旧的留着并记下「暂时刷新不了」；下一次读到就清掉")
    func refreshFailureKeepsOldEntries() async {
        let old = logEntry("2026-12-22T08:00:00Z", message: "old")
        let fresh = logEntry("2026-12-22T08:01:00Z", message: "new")
        let api = ScriptedSystemAPI(logs: [
            .value(logsPayload([old])), .failure(networkDown), .value(logsPayload([fresh])),
        ])
        let model = make(api)
        await model.refresh()
        await model.refresh()
        #expect(model.entries == [old])
        #expect(model.refreshFailed)
        await model.refresh()
        #expect(model.entries == [fresh])
        #expect(!model.refreshFailed)
    }

    @Test("切筛选之后晚到的旧答案不盖掉新的结果")
    func lateOldAnswerIsDiscarded() async {
        let old = logsPayload([logEntry("2026-12-22T07:59:00Z", unit: "onebox", message: "old filter")])
        let fresh = logsPayload(
            [logEntry("2026-12-22T07:59:30Z", unit: "mihomo", message: "new filter")], unit: .mihomo)
        let api = ScriptedSystemAPI(logs: [.hold, .value(fresh)])
        let model = make(api)
        model.start()
        #expect(await eventually { api.logsScript.heldCount == 1 })

        let change = Task { await model.select(unit: .mihomo) }
        #expect(await eventually { api.logsCalls.count == 2 })
        await change.value
        #expect(model.entries.map(\.message) == ["new filter"])

        api.logsScript.release(0, with: .success(old))
        for _ in 0..<5 { await Task.yield() }
        #expect(model.entries.map(\.message) == ["new filter"])
        model.stop()
    }

    @Test("自动刷新：打开后每五秒读一次，关掉或离开页面就不再读")
    func autoRefreshPollsEveryFiveSeconds() async {
        let clock = ManualClock()
        let api = ScriptedSystemAPI(logs: [.value(emptyLogs)])
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.logsCalls.count == 1 })
        #expect(clock.sleeperCount == 0, "没打开自动刷新时不该挂计时器")

        model.setAutoRefresh(true)
        #expect(await eventually { api.logsCalls.count == 2 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { api.logsCalls.count == 3 })
        #expect(await clock.waitForSleepers(1))

        model.setAutoRefresh(false)
        #expect(await eventually { clock.sleeperCount == 0 })
        await clock.advance(by: .seconds(15))
        #expect(api.logsCalls.count == 3)

        model.setAutoRefresh(true)
        #expect(await eventually { api.logsCalls.count == 4 })
        #expect(await clock.waitForSleepers(1))
        model.pause()
        await clock.advance(by: .seconds(20))
        #expect(api.logsCalls.count == 4)
        model.resume()
        #expect(await eventually { api.logsCalls.count == 5 })
        model.stop()
    }

    @Test("复制当前显示的行，成功提示「已复制日志」，剪贴板拒绝时也说明")
    func copiesAndReportsResult() async {
        let entries = [
            logEntry("2026-12-22T08:00:00Z", message: "onebox started"),
            logEntry("2026-12-22T08:01:00Z", level: .error, message: "failed"),
        ]
        let api = ScriptedSystemAPI(logs: [.value(logsPayload(entries))])
        let pasteboard = FakePasteboard()
        let toasts = ToastCenter()
        let model = make(api, pasteboard: pasteboard, toasts: toasts)
        await model.refresh()
        #expect(model.canCopy)

        model.copy()
        #expect(pasteboard.string == SystemLogsPresentation.copyText(entries))
        #expect(toastMessages(toasts, .success) == ["已复制日志"])

        pasteboard.refuse = true
        model.copy()
        #expect(toastMessages(toasts, .error) == [Clipboard.refusedMessage])
    }

    @Test("没有日志时不允许复制")
    func cannotCopyWhenEmpty() async {
        let api = ScriptedSystemAPI(logs: [.value(emptyLogs)])
        let model = make(api)
        await model.refresh()
        #expect(!model.canCopy)
    }
}

/// FakePasteboard 是测试里的剪贴板：refuse 为真时写进去也读不回来，模拟系统拒绝。
@MainActor
final class FakePasteboard: PasteboardWriting {
    private var stored: String?
    var refuse = false

    var string: String? {
        get { refuse ? nil : stored }
        set { stored = newValue }
    }
}
