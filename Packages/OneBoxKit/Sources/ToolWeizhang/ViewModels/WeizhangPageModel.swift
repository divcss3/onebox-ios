import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// WeizhangPageModel 是「违章举报」整页的状态，逻辑对应 Web 的 `WeizhangView.vue`：
/// 页面一打开就取启动信息（举报类型、车牌类型、上传分片大小，以及举报人资料还缺什么）与常用地址；
/// 取到之后「待提交」的列表才开始盯着后台的提交进展。三个上游的标签共用一个记录列表（`records`），
/// 标签右上角的数字不必等用户点进去：资料够查记录时页面一打开就问一次。
@MainActor @Observable
public final class WeizhangPageModel {
    /// Tab 是页面上的四个标签：本地待提交的举报，或上游记录的三个状态；原始值与 Web 的标签值一致（上游的状态码是 `0`、`3`、`4`）。
    public enum Tab: String, CaseIterable, Hashable, Sendable {
        case local
        case pending = "0"
        case success = "3"
        case failed = "4"

        public var title: String {
            switch self {
            case .local: WeizhangMessages.tabLocal
            case .pending: WeizhangMessages.tabPending
            case .success: WeizhangMessages.tabSuccess
            case .failed: WeizhangMessages.tabFailed
            }
        }
    }

    public private(set) var state: LoadState<WeizhangMeta> = .loading
    /// missing 是举报人资料里提交举报必填的还差几项：没填完时在页面顶部提醒。
    public private(set) var missing = 0
    /// recordsReady 说举报人资料里查询举报记录要的几项（token 与两项查询凭据）都填了吗：没填就不去问上游。
    public private(set) var recordsReady = false
    public var tab: Tab = .local
    /// counts 是上游按状态统计的三类数量，写在标签的右上角；还没问到、或资料不够查记录时是 nil。
    public private(set) var counts: WeizhangRecordCounts?
    public let presets: PresetsModel
    public let reports: ReportListModel
    public let records: RecordListModel

    /// RecordsKey 是记录列表此刻该看什么：换了（换标签、资料补全）就要从第一页重新开始，视图拿它当 `.task(id:)`。
    public struct RecordsKey: Hashable, Sendable {
        public let status: String
        public let ready: Bool
    }

    public var recordsKey: RecordsKey { RecordsKey(status: tab.rawValue, ready: recordsReady) }

    private let metaAPI: any WeizhangMetaAPI
    private let presetsAPI: any WeizhangPresetsAPI
    private let profileAPI: any WeizhangProfileAPI
    private let recordsAPI: any WeizhangRecordsAPI
    private let toasts: ToastCenter
    private let gate = LatestGate()
    /// countsGate 保证数字只被最新的一次问法写：记录列表带回了新数字，在路上的旧问法就作废。
    private let countsGate = LatestGate()
    /// countsTask 是同步的调用点补问数字的那个任务；测试要等它收场。
    @ObservationIgnored private(set) var countsTask: Task<Void, Never>?

    public init(
        metaAPI: any WeizhangMetaAPI, presetsAPI: any WeizhangPresetsAPI, profileAPI: any WeizhangProfileAPI,
        reportsAPI: any WeizhangReportsAPI, recordsAPI: any WeizhangRecordsAPI, toasts: ToastCenter,
        clock: any Clock<Duration> = ContinuousClock(), now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.metaAPI = metaAPI
        self.presetsAPI = presetsAPI
        self.profileAPI = profileAPI
        self.recordsAPI = recordsAPI
        self.toasts = toasts
        presets = PresetsModel(api: presetsAPI, toasts: toasts)
        reports = ReportListModel(api: reportsAPI, toasts: toasts, clock: clock, now: now)
        records = RecordListModel(api: recordsAPI)
        // 有举报提交出去，上游那边就多了一条受理中的：数字要跟上。记录列表每取一页都带回三类数字。
        reports.onSubmitted = { [weak self] _ in self?.refreshCountsInBackground() }
        records.onCounts = { [weak self] counts in self?.adopt(counts) }
    }

    /// meta 是启动信息；还没取到时是 nil。
    public var meta: WeizhangMeta? { state.value }

    // MARK: 加载

    /// load 取启动信息与常用地址，两样一起取、都取到才算好；已经有内容在显示时刷新失败不打扰，沿用旧的。
    public func load() async {
        let ticket = gate.begin()
        if state.value == nil { state = .loading }
        do {
            async let meta = metaAPI.meta()
            async let list = presetsAPI.presets()
            let (loadedMeta, loadedPresets) = try await (meta, list)
            if Task.isCancelled { return }
            guard gate.isCurrent(ticket) else { return }
            presets.replace(with: loadedPresets)
            missing = loadedMeta.profileMissing.count
            let needsCounts = updateRecordsReady(loadedMeta.recordsReady)
            state = .loaded(loadedMeta)
            reports.start()
            if needsCounts { await refreshCounts() }
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            guard gate.isCurrent(ticket) else { return }
            if state.value == nil { state = .failed(describeError(error)) }
        }
    }

    /// refresh 是下拉刷新：启动信息与常用地址重读一遍，待提交的列表也立刻读一次；
    /// 看着上游记录的标签时，那份列表从第一页重读，停在「待提交」就把标签上的数字问一遍。
    public func refresh() async {
        let wasReady = recordsReady
        await load()
        await reports.refresh()
        guard wasReady, recordsReady else { return }
        if tab == .local {
            await refreshCounts()
        } else {
            await records.restart()
        }
    }

    /// retry 是加载失败之后的「重试」。
    public func retry() async {
        state = .loading
        await load()
    }

    /// stop 在页面离开时放下后台的盯梢。
    public func stop() {
        gate.invalidate()
        countsGate.invalidate()
        countsTask?.cancel()
        countsTask = nil
        reports.stop()
        records.cancel()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { reports.pause() }
    public func resume() { reports.resume() }

    // MARK: 新保存的举报

    /// reportSaved 在新举报保存好之后调用：新保存的举报在「待提交」里，切回去让它就在眼前，再把它放进列表。
    public func reportSaved(_ report: WeizhangReport) async {
        tab = .local
        await reports.add(report)
    }

    // MARK: 详情

    /// detail 是此刻该显示的举报详情：待提交里点开的，或上游记录里点开的（带着那条记录）；都没有就是没有详情。
    /// 点开的那条已经不在列表里（提交成功被清掉、换了标签）时它自然就成了 nil，详情随之收起。
    public var detail: WeizhangDetail? {
        if let report = reports.viewing { return WeizhangDetail(report: report) }
        if let record = records.viewing, let local = record.local {
            return WeizhangDetail(report: local, record: record)
        }
        return nil
    }

    /// closeDetail 收起详情，不论它是从哪个列表打开的。
    public func closeDetail() {
        reports.closeDetail()
        records.closeDetail()
    }

    // MARK: 举报人资料

    /// makeProfileModel 造一个「举报人资料」弹层的模型；存好之后页面据此更新「还缺什么」。
    public func makeProfileModel() -> ProfileModel {
        ProfileModel(api: profileAPI, toasts: toasts) { [weak self] view in
            self?.profileSaved(view)
        }
    }

    /// profileSaved 在资料有了改动之后更新「还缺什么」的提示与能不能查举报记录。
    func profileSaved(_ view: WeizhangProfileView) {
        missing = WeizhangFormat.missingCount(view.fields)
        if updateRecordsReady(WeizhangFormat.canQueryRecords(view.fields)) {
            refreshCountsInBackground()
        }
    }

    // MARK: 标签

    /// badge 是标签右上角的数量：待提交的就是列表里有几条；上游记录的三类是上游给的计数（还没问到、查不了时不画）。
    public func badge(for tab: Tab) -> Int? {
        switch tab {
        case .local: reports.reports.count
        case .pending: counts?.pending
        case .success: counts?.success
        case .failed: counts?.failed
        }
    }

    /// tabChanged 在标签换了之后调用（视图的 `onChange`）：切回「待提交」，记录列表在途的请求就不再需要了，
    /// 作废它们，免得迟到的回答写进下次再打开的列表。
    public func tabChanged() {
        if tab == .local { records.cancel() }
    }

    // MARK: 上游的计数

    /// updateRecordsReady 记下资料够不够查举报记录：不够了，之前的数字就不能再当真；
    /// 够了而停在「待提交」，要补问一次数字（看着记录的标签时，记录列表加载自己就会带回数字），返回值就是「要补问」。
    private func updateRecordsReady(_ ready: Bool) -> Bool {
        guard ready != recordsReady else { return false }
        recordsReady = ready
        if !ready {
            countsGate.invalidate()
            counts = nil
            return false
        }
        return tab == .local
    }

    /// refreshCounts 向上游问一次第一页，只取三类计数写在标签上。取不到就让数字空着：它只是附带的信息，
    /// 不值得为它报错，点进标签会看到具体原因。
    func refreshCounts() async {
        guard recordsReady else { return }
        let ticket = countsGate.begin()
        do {
            let page = try await recordsAPI.records(status: Tab.pending.rawValue, page: 1)
            guard !Task.isCancelled, countsGate.isCurrent(ticket), recordsReady else { return }
            counts = page.counts
        } catch {
            // 角标只是附带的信息，不值得为它报错。
        }
    }

    /// refreshCountsInBackground 是同步的调用点（资料保存的回调、举报提交出去的回调）补问数字的办法。
    private func refreshCountsInBackground() {
        countsTask?.cancel()
        countsTask = Task { [weak self] in await self?.refreshCounts() }
    }

    /// adopt 收下记录列表带回来的计数：它比任何在路上的旧问法都新。
    private func adopt(_ counts: WeizhangRecordCounts) {
        countsGate.invalidate()
        self.counts = counts
    }
}
