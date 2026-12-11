import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 卡片上的三个操作（看详情、立即举报、删除）：逐条对应 Web `ReportRow.test.ts` 与 `ReportList.test.ts` 里的用例。
/// 任何测试都不会向真实的上游或云服务发请求，更不会提交真实的举报。
/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ReportActionsTests {
    private func makeModel(
        _ api: ScriptedWeizhangAPI, toasts: ToastCenter = ToastCenter(), clock: ManualClock = ManualClock()
    ) -> ReportListModel {
        let now = TestNow(DateParsing.iso8601("2026-12-09T01:00:00Z")!)
        return ReportListModel(api: api, toasts: toasts, clock: clock, now: { now.date })
    }

    /// loaded 造一个已经读到列表的模型。
    private func loaded(
        _ reports: [WeizhangReport], api: ScriptedWeizhangAPI = ScriptedWeizhangAPI(),
        toasts: ToastCenter = ToastCenter()
    ) async -> ReportListModel {
        api.reportsResults = [.success(reports)]
        let model = makeModel(api, toasts: toasts)
        await model.load()
        return model
    }

    // MARK: 立即举报

    @Test("点第一下只是问一声：不发请求，按钮等着确认")
    func firstTapOnlyAsks() async {
        let api = ScriptedWeizhangAPI()
        let model = await loaded([sampleReport(id: 1)], api: api)
        await model.tapSubmit(sampleReport(id: 1))
        #expect(api.submittedReportIDs.isEmpty)
        #expect(model.confirming[1] == .submit)
        #expect(model.busy[1] == nil)
    }

    @Test("第二下才请求服务器；换成服务器回的最新状态、说一声、并重新对一遍账")
    func secondTapSubmits() async {
        let api = ScriptedWeizhangAPI()
        let toasts = ToastCenter()
        api.reportsResults = [
            .success([sampleReport(id: 1)]), .success([sampleReport(id: 1, status: .submitting)]),
        ]
        let model = makeModel(api, toasts: toasts)
        await model.load()
        let report = sampleReport(id: 1)
        await model.tapSubmit(report)
        await model.tapSubmit(report)
        #expect(api.submittedReportIDs == [1])
        #expect(model.reports.first?.status == .submitting)
        #expect(toastMessages(toasts, .success) == [WeizhangMessages.submitStarted])
        #expect(toastMessages(toasts, .error).isEmpty)
        #expect(model.confirming[1] == nil)
        #expect(model.busy[1] == nil)
        #expect(api.reportsCalls == 2, "换掉之后马上再读一遍")
    }

    @Test("在第二下之前改了主意：撤销确认，没有请求")
    func calledOffBeforeSending() async {
        let api = ScriptedWeizhangAPI()
        let model = await loaded([sampleReport(id: 1)], api: api)
        await model.tapSubmit(sampleReport(id: 1))
        model.cancelConfirmation(1)
        #expect(model.confirming[1] == nil)
        #expect(api.submittedReportIDs.isEmpty)
    }

    @Test("服务器不收（资料没填全）：原话当提示，举报保持原样，要再来就从头问起")
    func refusedByTheServer() async {
        let api = ScriptedWeizhangAPI()
        api.submitReportResult = .failure(ApiError(status: 409, message: "举报人资料还没填全"))
        let toasts = ToastCenter()
        let model = await loaded([sampleReport(id: 1)], api: api, toasts: toasts)
        let report = sampleReport(id: 1)
        await model.tapSubmit(report)
        await model.tapSubmit(report)
        #expect(toastMessages(toasts, .error) == ["举报人资料还没填全"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(model.reports.first?.status == .scheduled)
        #expect(model.confirming[1] == nil)
        #expect(model.busy[1] == nil)
        #expect(api.reportsCalls == 1, "没成功就不必重新对账")
    }

    @Test("请求还在路上时不能再点：不会提交两次，删除也点不动")
    func notTwiceWhileInFlight() async {
        let api = ScriptedWeizhangAPI()
        api.holdSubmitReport = true
        let model = await loaded([sampleReport(id: 1)], api: api)
        let report = sampleReport(id: 1)
        await model.tapSubmit(report)
        let sending = Task { await model.tapSubmit(report) }
        #expect(await eventually { api.heldSubmitReportCount == 1 })
        #expect(model.busy[1] == .submit)
        await model.tapSubmit(report)
        await model.tapDelete(report)
        #expect(api.submittedReportIDs == [1])
        #expect(api.removedReportIDs.isEmpty)
        #expect(model.confirming[1] == .submit, "在途时点别的，不改变等着的确认")
        api.holdSubmitReport = false
        api.releaseSubmitReport()
        await sending.value
        #expect(api.submittedReportIDs == [1])
        #expect(model.busy[1] == nil)
    }

    @Test("请求在途时被取消（页面离开）：不弹提示，按钮恢复")
    func cancelledWhileInFlight() async {
        let api = ScriptedWeizhangAPI()
        api.holdSubmitReport = true
        let toasts = ToastCenter()
        let model = await loaded([sampleReport(id: 1)], api: api, toasts: toasts)
        let report = sampleReport(id: 1)
        await model.tapSubmit(report)
        let sending = Task { await model.tapSubmit(report) }
        #expect(await eventually { api.heldSubmitReportCount == 1 })
        sending.cancel()
        api.releaseSubmitReport()
        await sending.value
        #expect(toasts.toasts.isEmpty)
        #expect(model.busy[1] == nil)
        #expect(model.confirming[1] == nil)
    }

    @Test("按状态给出能做的事：等待与失败的能提交，提交中与已提交的不能")
    func whatCanBeSubmitted() async {
        #expect(WeizhangPresentation.canSubmit(sampleReport(status: .scheduled)))
        #expect(WeizhangPresentation.canSubmit(sampleReport(status: .failed)))
        #expect(!WeizhangPresentation.canSubmit(sampleReport(status: .submitting)))
        #expect(!WeizhangPresentation.canSubmit(sampleReport(status: .submitted)))
        let api = ScriptedWeizhangAPI()
        let model = await loaded([sampleReport(id: 1, status: .submitting)], api: api)
        await model.tapSubmit(sampleReport(id: 1, status: .submitting))
        #expect(model.confirming[1] == nil, "不该问的就不问")
        #expect(api.submittedReportIDs.isEmpty)
    }

    @Test("按钮上的字：失败了叫重新举报，其余叫立即举报，等着确认时叫确认举报")
    func submitTitles() {
        #expect(WeizhangPresentation.submitTitle(for: sampleReport(status: .scheduled), confirming: false) == "立即举报")
        #expect(WeizhangPresentation.submitTitle(for: sampleReport(status: .failed), confirming: false) == "重新举报")
        #expect(WeizhangPresentation.submitTitle(for: sampleReport(status: .scheduled), confirming: true) == "确认举报")
        #expect(WeizhangPresentation.submitTitle(for: sampleReport(status: .failed), confirming: true) == "确认举报")
    }

    // MARK: 删除

    @Test("第二下才删：服务器删了之后从列表里拿掉，说一声，也不当成提交成功")
    func deletesOnTheSecondTap() async {
        let api = ScriptedWeizhangAPI()
        let toasts = ToastCenter()
        let model = await loaded([sampleReport(id: 7), sampleReport(id: 8)], api: api, toasts: toasts)
        let report = sampleReport(id: 7)
        await model.tapDelete(report)
        #expect(api.removedReportIDs.isEmpty)
        #expect(model.confirming[7] == .delete)
        await model.tapDelete(report)
        #expect(api.removedReportIDs == [7])
        #expect(model.reports.map(\.id) == [8])
        #expect(toastMessages(toasts, .success) == [WeizhangMessages.deleted])
        #expect(model.confirming[7] == nil)
        #expect(model.busy[7] == nil)
    }

    @Test("删不掉（正在提交）：原话当提示，举报还在，要再来就从头问起")
    func keepsTheReportWhenItCannotBeDeleted() async {
        let api = ScriptedWeizhangAPI()
        api.removeReportFailure = ApiError(status: 409, message: "这条举报正在提交，等提交完成后再删除")
        let toasts = ToastCenter()
        let model = await loaded([sampleReport(id: 1)], api: api, toasts: toasts)
        let report = sampleReport(id: 1)
        await model.tapDelete(report)
        await model.tapDelete(report)
        #expect(toastMessages(toasts, .error) == ["这条举报正在提交，等提交完成后再删除"])
        #expect(model.reports.map(\.id) == [1])
        #expect(model.confirming[1] == nil)
    }

    @Test("正在提交的举报不能删：点了没有反应")
    func submittingCannotBeDeleted() async {
        #expect(!WeizhangPresentation.canDelete(sampleReport(status: .submitting)))
        #expect(WeizhangPresentation.canDelete(sampleReport(status: .scheduled)))
        #expect(WeizhangPresentation.canDelete(sampleReport(status: .failed)))
        let api = ScriptedWeizhangAPI()
        let model = await loaded([sampleReport(id: 1, status: .submitting)], api: api)
        await model.tapDelete(sampleReport(id: 1, status: .submitting))
        #expect(model.confirming[1] == nil)
        #expect(api.removedReportIDs.isEmpty)
    }

    @Test("一条举报同一时刻只问一件事：问了提交又点删除，就改问删除")
    func asksAboutOneThingAtATime() async {
        let api = ScriptedWeizhangAPI()
        let model = await loaded([sampleReport(id: 1)], api: api)
        let report = sampleReport(id: 1)
        await model.tapSubmit(report)
        #expect(model.confirming[1] == .submit)
        await model.tapDelete(report)
        #expect(model.confirming[1] == .delete)
        #expect(api.submittedReportIDs.isEmpty)
        #expect(api.removedReportIDs.isEmpty)
    }

    @Test("各条举报互不相干：这条在问提交，那条可以在问删除")
    func rowsAreIndependent() async {
        let model = await loaded([sampleReport(id: 1), sampleReport(id: 2)])
        await model.tapSubmit(sampleReport(id: 1))
        await model.tapDelete(sampleReport(id: 2))
        #expect(model.confirming == [1: .submit, 2: .delete])
    }

    // MARK: 过时的确认

    @Test("后台已经在提交这条了：等着的「确认举报」撤销，免得状态再变回来时冷不防冒出来")
    func withdrawsAConfirmationThatCannotBeAskedAnyMore() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1)]),
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([sampleReport(id: 1, status: .failed)]),
        ]
        let model = makeModel(api)
        await model.load()
        await model.tapSubmit(sampleReport(id: 1))
        #expect(model.confirming[1] == .submit)
        await model.load()
        #expect(model.confirming[1] == nil)
        await model.load()
        #expect(model.confirming[1] == nil, "失败之后重新来，要从头问起")
    }

    @Test("等着的「确认删除」遇上它被提交了：撤销；遇上它没了：也撤销")
    func withdrawsADeleteConfirmationToo() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1), sampleReport(id: 2)]),
            .success([sampleReport(id: 1, status: .submitting), sampleReport(id: 2)]),
            .success([sampleReport(id: 1, status: .submitting)]),
        ]
        let model = makeModel(api)
        await model.load()
        await model.tapDelete(sampleReport(id: 1))
        await model.tapDelete(sampleReport(id: 2))
        #expect(model.confirming == [1: .delete, 2: .delete])
        await model.load()
        #expect(model.confirming == [2: .delete])
        await model.load()
        #expect(model.confirming.isEmpty)
    }

    @Test("还能问的确认，读到最新列表之后留着")
    func keepsAConfirmationThatStillHolds() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1)]), .success([sampleReport(id: 1, attempts: 1)])]
        let model = makeModel(api)
        await model.load()
        await model.tapSubmit(sampleReport(id: 1))
        await model.load()
        #expect(model.confirming[1] == .submit)
    }

    // MARK: 详情

    @Test("打开一条举报的详情，再关掉")
    func opensAndClosesTheDetail() async {
        let model = await loaded([sampleReport(id: 1), sampleReport(id: 2)])
        #expect(model.viewing == nil)
        model.showDetail(sampleReport(id: 2))
        #expect(model.viewing?.id == 2)
        model.closeDetail()
        #expect(model.viewing == nil)
    }

    @Test("详情开着的时候读到新状态：详情跟着变")
    func theOpenDetailFollowsTheLatestRead() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [
            .success([sampleReport(id: 1, status: .submitting)]),
            .success([sampleReport(id: 1, status: .failed, lastError: "上游暂时不可用")]),
        ]
        let model = makeModel(api)
        await model.load()
        model.showDetail(sampleReport(id: 1))
        #expect(model.viewing?.status == .submitting)
        await model.load()
        #expect(model.viewing?.status == .failed)
        #expect(model.viewing?.lastError == "上游暂时不可用")
    }

    @Test("看着详情的那条提交出去、被清掉了：详情随之收起")
    func theDetailGoesWhenTheReportIsGone() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, status: .submitting)]), .success([])]
        let model = makeModel(api)
        await model.load()
        model.showDetail(sampleReport(id: 1))
        #expect(model.viewing != nil)
        await model.load()
        #expect(model.viewing == nil)
    }
}
