import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

@MainActor
struct ReportListModelTests {
    /// makeModel 的「现在」是 2026-12-09 01:00 UTC：比 `sampleReport` 默认的提交时刻（02:00）早一小时。
    private func makeModel(
        _ api: ScriptedWeizhangAPI, toasts: ToastCenter = ToastCenter(), clock: ManualClock = ManualClock(),
        now: TestNow? = nil
    ) -> ReportListModel {
        let now = now ?? TestNow(DateParsing.iso8601("2026-12-09T01:00:00Z")!)
        return ReportListModel(api: api, toasts: toasts, clock: clock, now: { now.date })
    }

    // MARK: 读取

    @Test("读到什么就显示什么：就绪之后列表按服务器给的顺序")
    func loadsTheList() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 2), sampleReport(id: 1)])]
        let model = makeModel(api)
        #expect(model.phase == .loading)
        await model.load()
        #expect(model.phase == .ready)
        #expect(model.reports.map(\.id) == [2, 1])
    }

    @Test("第一次就读不到：写下服务器的原话；重试之后恢复")
    func firstLoadFailsThenRetry() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.failure(networkDown), .success([sampleReport()])]
        let model = makeModel(api)
        await model.load()
        #expect(model.phase == .failed(networkDown.message))
        await model.retry()
        #expect(model.phase == .ready)
        #expect(model.reports.count == 1)
    }

    @Test("盯着的途中读失败（网络抖了一下）：已经显示的列表不动，也不弹提示")
    func laterFailureKeepsTheList() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1)]), .failure(networkDown)]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        await model.load()
        #expect(model.phase == .ready)
        #expect(model.reports.map(\.id) == [1])
        #expect(toasts.toasts.isEmpty)
    }

    @Test("迟到的旧回答不能盖掉新的")
    func staleReadIsIgnored() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1)]), .success([sampleReport(id: 2)])]
        let model = makeModel(api)
        api.holdReports = true
        let slow = Task { await model.load() }
        #expect(await eventually { api.heldReportsCount == 1 })
        api.holdReports = false
        await model.load()
        #expect(model.reports.map(\.id) == [2])
        api.releaseReports()
        await slow.value
        #expect(model.reports.map(\.id) == [2], "先发出的那次后到，不该把列表换回旧的")
    }

    // MARK: 轮询

    @Test("平时半分钟读一次：不到点不读，到点就读")
    func idlePolling() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport()])]
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        model.start()
        #expect(await eventually { api.reportsCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .milliseconds(29_999))
        #expect(api.reportsCalls == 1)
        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { api.reportsCalls == 2 })
        model.stop()
    }

    @Test("有举报正在提交就盯紧：3 秒一次；没有了就回到半分钟")
    func fastWhileSubmitting() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(status: .submitting)]), .success([sampleReport()])]
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        model.start()
        #expect(await eventually { api.reportsCalls == 1 })
        #expect(await eventually { model.interval == .seconds(3) })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(3))
        #expect(await eventually { api.reportsCalls == 2 })
        #expect(await eventually { model.interval == .seconds(30) })
        model.stop()
    }

    @Test("刚请求「立即举报」之后盯紧一分钟，过了就回到半分钟")
    func fastWindowAfterReplace() async {
        let api = ScriptedWeizhangAPI()
        let now = TestNow(DateParsing.iso8601("2026-12-09T01:00:00Z")!)
        let model = makeModel(api, now: now)
        await model.replace(sampleReport(id: 1, status: .submitting))
        #expect(model.interval == .seconds(3))
        now.advance(by: 59)
        #expect(model.interval == .seconds(3))
        now.advance(by: 2)
        #expect(model.interval == .seconds(30))
    }

    @Test("应用进了后台不读；回到前台立刻补读一次")
    func pausesInTheBackground() async {
        let api = ScriptedWeizhangAPI()
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        model.start()
        #expect(await eventually { api.reportsCalls == 1 })
        model.pause()
        await clock.advance(by: .seconds(120))
        #expect(api.reportsCalls == 1)
        model.resume()
        #expect(await eventually { api.reportsCalls == 2 })
        model.stop()
    }

    @Test("开始是幂等的：重复开始不会多开一个轮询")
    func startIsIdempotent() async {
        let api = ScriptedWeizhangAPI()
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        model.start()
        model.start()
        #expect(await eventually { api.reportsCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(clock.sleeperCount == 1)
        model.stop()
    }

    @Test("停下之后不再读，再开始又能读")
    func stopThenStartAgain() async {
        let api = ScriptedWeizhangAPI()
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        model.start()
        #expect(await eventually { api.reportsCalls == 1 })
        model.stop()
        await clock.advance(by: .seconds(120))
        #expect(api.reportsCalls == 1)
        model.start()
        #expect(await eventually { api.reportsCalls == 2 })
        model.stop()
    }

    @Test("页面被换掉、模型被释放：轮询跟着停，不留下计时器")
    func releasingTheModelStopsPolling() async {
        let api = ScriptedWeizhangAPI()
        let clock = ManualClock()
        var model: ReportListModel? = makeModel(api, clock: clock)
        model?.start()
        #expect(await eventually { api.reportsCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        model = nil
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    // MARK: 提交成功的举报只是「消失了」

    @Test("看见它正在提交、下一次读不到它了：提示已提交，并告诉页面去看上游的记录")
    func announcesASubmittedReport() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, status: .submitting)]), .success([])]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        var submitted: [Int] = []
        model.onSubmitted = { submitted.append($0) }
        await model.load()
        await model.load()
        #expect(toastMessages(toasts, .success) == ["举报已提交，可在「受理中」查看进度"])
        #expect(submitted == [1])
    }

    @Test("几条一起提交出去：一句话说清条数")
    func announcesSeveral() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1, status: .submitting), sampleReport(id: 2, status: .submitting)]),
            .success([]),
        ]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        var submitted: [Int] = []
        model.onSubmitted = { submitted.append($0) }
        await model.load()
        await model.load()
        #expect(toastMessages(toasts, .success) == ["2 条举报已提交，可在「受理中」查看进度"])
        #expect(submitted == [2])
    }

    @Test("约定的时刻已到、两次查看之间就提交完了：也算提交成功")
    func dueReportCountsAsSubmitted() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, submitAt: "2026-12-09T00:59:00Z")]), .success([])]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        await model.load()
        #expect(toastMessages(toasts, .success).count == 1)
    }

    @Test("时刻还早的举报不见了：是在别处删的，不说「已提交」")
    func earlyReportVanishingIsNotASubmission() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, submitAt: "2026-12-09T05:00:00Z")]), .success([])]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        var submitted = 0
        model.onSubmitted = { submitted += $0 }
        await model.load()
        await model.load()
        #expect(toasts.toasts.isEmpty)
        #expect(submitted == 0)
    }

    @Test("在这里删掉的举报：即使它当时在提交中，消失了也不说「已提交」")
    func deletedHereIsNotASubmission() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, status: .submitting)]), .success([])]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        model.drop(1)
        #expect(model.reports.isEmpty)
        await model.load()
        #expect(toasts.toasts.isEmpty)
    }

    @Test("删除之前发出的读取把它带了回来：之后它再消失，仍不是提交成功")
    func lateReadBringsItBack() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([]),
        ]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        model.drop(1)
        await model.load()
        #expect(model.reports.map(\.id) == [1], "服务器还没来得及删，读回来了")
        await model.load()
        #expect(toasts.toasts.isEmpty)
    }

    @Test("编号会被复用：新保存的举报与之前删掉的同号，它之后提交成功要照常提示")
    func reusedIDIsAnotherReport() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([]), .success([sampleReport(id: 1, status: .submitting)]), .success([]),
        ]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        model.drop(1)
        await model.add(sampleReport(id: 1, status: .submitting))
        await model.load()
        #expect(toastMessages(toasts, .success).count == 1)
    }

    @Test("服务器确认查不到了，就不再记着这条删除：之后同号的另一条举报提交成功，照常提示")
    func confirmedDeletionIsForgotten() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([]),
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([]),
        ]
        let toasts = ToastCenter()
        let model = makeModel(api, toasts: toasts)
        await model.load()
        model.drop(1)
        await model.load()
        #expect(toasts.toasts.isEmpty, "这条是在这里删掉的")
        await model.load()
        #expect(model.reports.map(\.id) == [1], "编号被另一条举报用了")
        await model.load()
        #expect(toastMessages(toasts, .success).count == 1)
    }

    // MARK: 本地的改动

    @Test("新保存了一条：先放在最前面，再向服务器对一遍")
    func addPutsItFirst() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1)]), .success([sampleReport(id: 2), sampleReport(id: 1)])]
        let model = makeModel(api)
        await model.load()
        api.holdReports = true
        let adding = Task { await model.add(sampleReport(id: 2)) }
        #expect(await eventually { api.heldReportsCount == 1 })
        #expect(model.reports.map(\.id) == [2, 1], "对账的读取还在路上，先看见新的")
        api.holdReports = false
        api.releaseReports()
        await adding.value
        #expect(model.reports.map(\.id) == [2, 1])
        #expect(api.reportsCalls == 2)
    }

    @Test("请求了立即举报：换成服务器回的最新状态，并马上再读一遍对一对")
    func replaceSwapsAndRereads() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1)]), .success([sampleReport(id: 1, status: .submitting)]),
        ]
        let model = makeModel(api)
        await model.load()
        await model.replace(sampleReport(id: 1, status: .submitting))
        #expect(model.reports.first?.status == .submitting)
        #expect(api.reportsCalls == 2)
    }
}
