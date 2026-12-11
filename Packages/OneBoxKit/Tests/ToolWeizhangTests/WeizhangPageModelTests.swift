import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct WeizhangPageModelTests {
    private func makeModel(
        _ api: ScriptedWeizhangAPI, records: ScriptedRecordsAPI = ScriptedRecordsAPI(),
        toasts: ToastCenter = ToastCenter(), clock: ManualClock = ManualClock()
    ) -> WeizhangPageModel {
        WeizhangPageModel(
            metaAPI: api, presetsAPI: api, profileAPI: api, reportsAPI: api, recordsAPI: records, toasts: toasts,
            clock: clock)
    }

    /// 资料里查询举报记录要的三项都填了的一份：保存之后页面据此认为能查了。
    private func queryableProfile() -> WeizhangProfileView {
        WeizhangProfileView(
            fields: sampleFields(
                filled: fullProfile.merging(["query_id_card": "FixtureQueryId", "query_token": "FixtureQueryToken"]) {
                    _, new in new
                }))
    }

    // MARK: 加载

    @Test("打开页面：取启动信息与常用地址，资料还缺几项也记下；取到之后待提交的列表开始盯着")
    func loadsEverything() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["id_card", "token"], recordsReady: false))
        api.presetsResult = .success([samplePreset(2), samplePreset(1)])
        api.reportsResults = [.success([sampleReport(id: 5)])]
        let model = makeModel(api)
        #expect(model.state.isLoading)
        await model.load()
        #expect(model.meta?.defaultReportType == 8)
        #expect(model.missing == 2)
        #expect(!model.recordsReady)
        #expect(model.presets.items.map(\.id) == [2, 1])
        #expect(await eventually { model.reports.reports.map(\.id) == [5] })
        model.stop()
    }

    @Test("启动信息读不到：页面进入失败态，列表还没有开始盯；重试之后恢复")
    func metaFailureThenRetry() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .failure(networkDown)
        let model = makeModel(api)
        await model.load()
        #expect(model.state.failureMessage == networkDown.message)
        #expect(api.reportsCalls == 0, "页面没起来，不去盯举报列表")

        api.metaResult = .success(sampleMeta())
        await model.retry()
        #expect(model.meta != nil)
        #expect(await eventually { api.reportsCalls >= 1 })
        model.stop()
    }

    @Test("常用地址读不到也算页面没起来：两样都取到才开始")
    func presetsFailureFailsThePage() async {
        let api = ScriptedWeizhangAPI()
        api.presetsResult = .failure(ApiError(status: 500, message: "读不出常用地址"))
        let model = makeModel(api)
        await model.load()
        #expect(model.state.failureMessage == "读不出常用地址")
        #expect(api.reportsCalls == 0)
    }

    @Test("已经有内容时刷新失败：沿用旧的，不把页面换成失败态")
    func refreshFailureKeepsTheContent() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"]))
        let model = makeModel(api)
        await model.load()
        api.metaResult = .failure(networkDown)
        await model.load()
        #expect(model.meta != nil)
        #expect(model.missing == 1)
        model.stop()
    }

    @Test("刷新时读到资料补全了：提醒随之消失")
    func refreshUpdatesTheMissingBanner() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"]))
        let model = makeModel(api)
        await model.load()
        #expect(model.missing == 1)
        api.metaResult = .success(sampleMeta())
        await model.load()
        #expect(model.missing == 0)
        model.stop()
    }

    @Test("迟到的旧回答不能盖掉新的")
    func staleLoadIsIgnored() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["name", "mobile", "token"]))
        api.holdMeta = true
        let model = makeModel(api)
        let slow = Task { await model.load() }
        #expect(await eventually { api.heldMetaCount == 1 })
        api.holdMeta = false
        api.metaResult = .success(sampleMeta(missing: ["token"]))
        await model.load()
        #expect(model.missing == 1)
        api.releaseMeta()
        await slow.value
        #expect(model.missing == 1, "先发出的那次后到，不该把「还缺几项」换回旧的")
        model.stop()
    }

    @Test("停下之后不再盯举报列表")
    func stopStopsThePolling() async {
        let api = ScriptedWeizhangAPI()
        let clock = ManualClock()
        let model = makeModel(api, clock: clock)
        await model.load()
        #expect(await eventually { api.reportsCalls == 1 })
        model.stop()
        await clock.advance(by: .seconds(120))
        #expect(api.reportsCalls == 1)
    }

    // MARK: 举报人资料

    @Test("资料存好之后：还缺几项与能不能查记录随之更新")
    func profileSavedUpdatesTheBanner() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["id_card", "token"], recordsReady: false))
        api.profileResult = .success(
            WeizhangProfileView(fields: sampleFields(filled: fullProfile.filter { $0.key != "token" })))
        let model = makeModel(api)
        await model.load()
        #expect(model.missing == 2)

        let profile = model.makeProfileModel()
        await profile.load()
        profile.drafts["token"] = "FixtureToken_not_real"
        profile.drafts["query_id_card"] = "FixtureQueryId"
        profile.drafts["query_token"] = "FixtureQueryToken"
        #expect(await profile.save())
        #expect(model.missing == 0)
        #expect(model.recordsReady)
        model.stop()
    }

    @Test("清掉一个必填项：提醒重新出现")
    func clearingARequiredFieldBringsTheBannerBack() async {
        let api = ScriptedWeizhangAPI()
        let model = makeModel(api)
        await model.load()
        #expect(model.missing == 0)
        let profile = model.makeProfileModel()
        await profile.load()
        profile.drafts["mobile"] = ""
        #expect(await profile.save())
        #expect(model.missing == 1)
        model.stop()
    }

    // MARK: 标签

    @Test("四个标签的值与名字和 Web 一致，上游的状态码是 0、3、4")
    func tabs() {
        #expect(WeizhangPageModel.Tab.allCases.map(\.rawValue) == ["local", "0", "3", "4"])
        #expect(WeizhangPageModel.Tab.allCases.map(\.title) == ["待提交", "受理中", "审核通过", "审核未通过"])
        #expect(WeizhangPageModel.Tab(rawValue: "0") == .pending)
    }

    @Test("标签右上角的数量：待提交是列表里的条数，上游三类是资料够用时页面一打开问到的计数")
    func badges() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1), sampleReport(id: 2)])]
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 1)))
        let model = makeModel(api, records: records)
        #expect(model.badge(for: .local) == 0)
        #expect(model.badge(for: .pending) == nil)
        await model.load()
        #expect(await eventually { model.badge(for: .local) == 2 })
        #expect(model.badge(for: .pending) == 13)
        #expect(model.badge(for: .success) == 2)
        #expect(model.badge(for: .failed) == 1)
        #expect(records.calls == ["0:1"], "只问了一次第一页，不必等用户点进标签")
        model.stop()
    }

    @Test("资料不够查记录：不去问上游，三个数字都没有")
    func notReadyAsksNothing() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"], recordsReady: false))
        let records = ScriptedRecordsAPI()
        records.answer(samplePage())
        let model = makeModel(api, records: records)
        await model.load()
        #expect(records.calls.isEmpty)
        #expect([WeizhangPageModel.Tab.pending, .success, .failed].allSatisfy { model.badge(for: $0) == nil })
        model.stop()
    }

    @Test("问不到数字：让它空着，不报错，页面照常")
    func countsFailureIsSilent() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.fail(status: "0", page: 1)
        let toasts = ToastCenter()
        let model = makeModel(api, records: records, toasts: toasts)
        await model.load()
        #expect(model.state.value != nil)
        #expect(model.badge(for: .pending) == nil)
        #expect(toasts.toasts.isEmpty)
        model.stop()
    }

    @Test("资料补全：停在待提交时补问一次数字；之后又不够了，旧数字不再当真")
    func profileSavedTogglesTheCounts() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"], recordsReady: false))
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 4, success: 1, failed: 0)))
        let model = makeModel(api, records: records)
        await model.load()
        #expect(model.badge(for: .pending) == nil)

        model.profileSaved(queryableProfile())
        #expect(model.recordsReady)
        await model.countsTask?.value
        #expect(model.badge(for: .pending) == 4)

        model.profileSaved(WeizhangProfileView(fields: sampleFields(filled: fullProfile)))
        #expect(!model.recordsReady)
        #expect(model.badge(for: .pending) == nil, "查不了了，之前的数字不能再当真")
        model.stop()
    }

    @Test("资料补全时正看着记录的标签：数字由记录列表自己带回来，页面不另外问")
    func profileSavedOnARecordTabDoesNotAsk() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"], recordsReady: false))
        let records = ScriptedRecordsAPI()
        records.answer(samplePage())
        let model = makeModel(api, records: records)
        await model.load()
        model.tab = .pending
        model.profileSaved(queryableProfile())
        #expect(model.recordsReady)
        #expect(model.countsTask == nil)
        #expect(records.calls.isEmpty)
        model.stop()
    }

    @Test("记录列表每取一页带回的计数，写在标签上")
    func listCountsReachTheBadges() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 2)))
        records.answer(samplePage(status: "3", counts: sampleCounts(pending: 14, success: 3, failed: 2)))
        let model = makeModel(api, records: records)
        await model.load()
        #expect(model.badge(for: .pending) == 13)
        model.tab = .success
        await model.records.restart(status: "3", ready: true)
        #expect(model.badge(for: .pending) == 14)
        #expect(model.badge(for: .success) == 3)
        model.stop()
    }

    @Test("有举报提交出去：上游多了一条受理中的，数字跟上")
    func submittedReportRefreshesTheCounts() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 1, status: .submitting)]), .success([])]
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 2)))
        let toasts = ToastCenter()
        let model = makeModel(api, records: records, toasts: toasts)
        await model.load()
        #expect(await eventually { model.badge(for: .local) == 1 })
        #expect(model.badge(for: .pending) == 13)

        records.answer(samplePage(counts: sampleCounts(pending: 14, success: 2, failed: 2)))
        await model.reports.refresh()
        await model.countsTask?.value
        #expect(model.badge(for: .pending) == 14)
        #expect(toastMessages(toasts, .success).count == 1)
        model.stop()
    }

    @Test("在路上的旧问法晚到：不能盖掉记录列表刚带回来的新数字")
    func staleCountsAreDropped() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"], recordsReady: false))
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 2)))
        records.hold(status: "0", page: 1)
        let model = makeModel(api, records: records)
        await model.load()
        model.profileSaved(queryableProfile())
        #expect(await eventually { records.heldCount(status: "0", page: 1) == 1 })

        records.answer(samplePage(status: "3", counts: sampleCounts(pending: 99, success: 5, failed: 5)))
        model.tab = .success
        await model.records.restart(status: "3", ready: true)
        #expect(model.badge(for: .pending) == 99)

        records.release(status: "0", page: 1)
        await model.countsTask?.value
        #expect(model.badge(for: .pending) == 99, "晚到的旧回答被丢掉")
        model.stop()
    }

    @Test("页面停下之后：在路上的数字问法晚到，也不写在标签上")
    func stopDropsInFlightCounts() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 8)))
        records.hold(status: "0", page: 1)
        let model = makeModel(api, records: records)
        async let loading: Void = model.load()
        #expect(await eventually { records.heldCount(status: "0", page: 1) == 1 })

        model.stop()
        records.release(status: "0", page: 1)
        await loading
        #expect(model.badge(for: .pending) == nil)
    }

    @Test("切回待提交：记录列表在途的请求作废，迟到的回答不写进列表")
    func switchingBackCancelsTheList() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 2)))
        let model = makeModel(api, records: records)
        await model.load()
        records.answer(samplePage(page: 1, items: [sampleRecord("1")]))
        records.hold(status: "0", page: 1)
        model.tab = .pending
        let loading = Task { await model.records.restart(status: "0", ready: true) }
        #expect(await eventually { records.heldCount(status: "0", page: 1) == 1 })

        model.tab = .local
        model.tabChanged()
        records.release(status: "0", page: 1)
        await loading.value
        #expect(model.records.items.isEmpty)
        model.stop()
    }

    @Test("换到上游的标签不会作废列表：只有切回待提交才会")
    func switchingBetweenRecordTabsKeepsTheList() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(items: [sampleRecord("1")]))
        let model = makeModel(api, records: records)
        await model.load()
        model.tab = .pending
        await model.records.restart(status: "0", ready: true)
        #expect(model.records.items.count == 1)
        model.tab = .success
        model.tabChanged()
        #expect(model.records.items.count == 1, "换到别的上游标签由视图重新开始，这里不动它")
        model.stop()
    }

    @Test("记录列表该看什么：换标签、资料补全都会变，视图据此重新开始")
    func recordsKeyFollowsTabAndReadiness() async {
        let api = ScriptedWeizhangAPI()
        api.metaResult = .success(sampleMeta(missing: ["token"], recordsReady: false))
        let model = makeModel(api)
        await model.load()
        model.tab = .pending
        let notReady = model.recordsKey
        #expect(notReady == WeizhangPageModel.RecordsKey(status: "0", ready: false))
        model.tab = .failed
        #expect(model.recordsKey != notReady)
        model.profileSaved(queryableProfile())
        #expect(model.recordsKey == WeizhangPageModel.RecordsKey(status: "4", ready: true))
        model.stop()
    }

    @Test("下拉刷新：停在待提交就把数字问一遍，看着记录的标签就把那份列表从第一页重读")
    func pullToRefresh() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        records.answer(samplePage(counts: sampleCounts(pending: 13, success: 2, failed: 2), items: [sampleRecord("1")]))
        let model = makeModel(api, records: records)
        await model.load()
        #expect(records.callCount(status: "0", page: 1) == 1)

        await model.refresh()
        #expect(records.callCount(status: "0", page: 1) == 2, "停在待提交：问一遍数字")

        model.tab = .pending
        await model.records.restart(status: "0", ready: true)
        #expect(records.callCount(status: "0", page: 1) == 3)
        await model.refresh()
        #expect(records.callCount(status: "0", page: 1) == 4, "看着记录的标签：列表从第一页重读，不另问数字")
        #expect(model.records.items.map(\.id) == ["1"])
        model.stop()
    }

    @Test("新保存的举报：切回待提交，并且就在列表最前面")
    func aSavedReportShowsUpFirstInThePendingList() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 5)]), .success([sampleReport(id: 9), sampleReport(id: 5)])]
        let model = makeModel(api)
        await model.load()
        #expect(await eventually { model.reports.reports.map(\.id) == [5] })
        model.tab = .success

        await model.reportSaved(sampleReport(id: 9))

        #expect(model.tab == .local)
        #expect(model.reports.reports.map(\.id) == [9, 5])
        model.stop()
    }

    // MARK: 详情

    @Test("待提交里点开的详情：只有举报，没有上游的记录；关掉之后没有详情")
    func detailOfAPendingReport() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 5)])]
        let model = makeModel(api)
        await model.load()
        #expect(await eventually { model.reports.reports.map(\.id) == [5] })
        #expect(model.detail == nil)
        model.reports.showDetail(sampleReport(id: 5))
        #expect(model.detail?.report.id == 5)
        #expect(model.detail?.record == nil)
        model.closeDetail()
        #expect(model.detail == nil)
        model.stop()
    }

    @Test("上游记录里点开的详情：带着本地的举报与那条记录；关掉之后没有详情")
    func detailOfARecord() async {
        let api = ScriptedWeizhangAPI()
        let records = ScriptedRecordsAPI()
        let local = detailReport(id: 5, status: .submitted)
        records.answer(samplePage(status: "3", items: [sampleRecord("1", status: "3", local: local)]))
        let model = makeModel(api, records: records)
        await model.records.restart(status: "3", ready: true)
        model.records.showDetail(model.records.items[0])
        #expect(model.detail?.report.id == 5)
        #expect(model.detail?.record?.id == "1")
        model.closeDetail()
        #expect(model.detail == nil)
        #expect(model.records.viewing == nil)
        model.stop()
    }

    @Test("看着详情的举报提交出去被清掉了：页面上不再有详情")
    func detailGoesWithTheReport() async {
        let api = ScriptedWeizhangAPI()
        api.reportsResults = [.success([sampleReport(id: 5, status: .submitting)]), .success([])]
        let model = makeModel(api)
        await model.load()
        #expect(await eventually { model.reports.reports.map(\.id) == [5] })
        model.reports.showDetail(sampleReport(id: 5))
        #expect(model.detail != nil)
        await model.reports.refresh()
        #expect(model.detail == nil)
        model.stop()
    }
}
