import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ReportListModel 是「待提交」标签里的本地举报列表，逻辑对应 Web 的 `ReportList.vue`：
/// 有举报正在提交就盯紧一点（3 秒一次）；平时半分钟看一次，到了约定的时刻，后台一提交这里就能跟上。
/// 提交成功的举报不再属于待提交，列表里不会留下「已提交」：它只是消失了，所以这里要说一声，并告诉页面去哪里找它。
@MainActor @Observable
public final class ReportListModel {
    public static let fastInterval: Duration = .seconds(3)
    public static let idleInterval: Duration = .seconds(30)
    /// fastWindow 是刚请求「立即举报」之后盯紧的时长：后台要一两秒才会接手，这一分钟里也盯紧。
    public static let fastWindow: TimeInterval = 60

    public enum Phase: Equatable, Sendable {
        case loading
        case ready
        case failed(String)
    }

    /// RowAction 是一张卡片上两件不能反悔的事：提交出去、删掉。各点两下才生效。
    public enum RowAction: Equatable, Sendable {
        case submit
        case delete
    }

    public private(set) var reports: [WeizhangReport] = []
    public private(set) var phase: Phase = .loading
    /// confirming 是哪些举报在等第二下点击；一条举报同一时刻只问一件事，各条之间互不相干。
    public private(set) var confirming: [Int: RowAction] = [:]
    /// busy 是哪些举报有请求在途：期间它的按钮都不能再点。
    public private(set) var busy: [Int: RowAction] = [:]
    /// viewingID 是正在看详情的那条举报。它从列表里消失（提交成功被清掉、在别处删了）时详情随之收起：见 `viewing`。
    public private(set) var viewingID: Int?
    /// pendingEditID 是用户点了「编辑」、详情还没完全消失时记着的编号；详情 `onDismiss` 里再弹出编辑表单。
    public private(set) var pendingEditID: Int?
    /// onSubmitted 在有举报提交出去之后被调用：它们已不在这里，页面该去看看上游的记录。
    @ObservationIgnored public var onSubmitted: (@MainActor (Int) -> Void)?

    private let api: any WeizhangReportsAPI
    private let toasts: ToastCenter
    private let clock: any Clock<Duration>
    private let now: @Sendable () -> Date
    private let gate = LatestGate()
    /// fastUntil 之前盯紧；`distantPast` 是没有要盯的。
    private var fastUntil = Date.distantPast
    /// deletedHere 是在这里删掉、服务器还没确认查不到的举报：删除之前发出的查看可能把它带回来，之后它再消失不是「提交成功」。
    private var deletedHere: Set<Int> = []
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        api: any WeizhangReportsAPI, toasts: ToastCenter, clock: any Clock<Duration> = ContinuousClock(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.api = api
        self.toasts = toasts
        self.clock = clock
        self.now = now
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// isSubmitting 说此刻有没有举报正在提交。
    public var isSubmitting: Bool { reports.contains { $0.status == .submitting } }

    /// viewing 是此刻该显示详情的那条举报，永远是列表里最新的一份（详情开着时状态变了，详情跟着变）；
    /// 它已不在列表里就是 nil，详情随之收起。
    public var viewing: WeizhangReport? {
        guard let viewingID else { return nil }
        return reports.first { $0.id == viewingID }
    }

    /// interval 是此刻该用的轮询间隔。
    var interval: Duration {
        isSubmitting || now() < fastUntil ? Self.fastInterval : Self.idleInterval
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: interval, clock: clock) { [weak self] in
            await self?.load()
        }
        polling = loop
        loop.start()
    }

    public func stop() {
        polling?.stop()
        polling = nil
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完；已经有一次在跑就并入它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// retry 是第一次加载失败之后的「重试」：先回到「加载中」，再读。
    public func retry() async {
        phase = .loading
        await refresh()
    }

    // MARK: 读取

    /// load 读一遍列表。轮询里的失败（网络抖了一下）不去动已经显示的列表；只有一直没取到过时才显示失败。
    func load() async {
        let ticket = gate.begin()
        let latest: [WeizhangReport]
        do {
            latest = try await api.reports()
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            guard gate.isCurrent(ticket) else { return }
            if phase != .ready { phase = .failed(describeError(error)) }
            return
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        announceSubmitted(before: reports, after: latest)
        reports = latest
        phase = .ready
        withdrawStaleConfirmations()
        syncInterval()
    }

    /// withdrawStaleConfirmations 撤销那些再也问不成的确认：后台已经在提交这条举报了，它就不能再「确认举报」、也不能「确认删除」；
    /// 它已经不在了更不必说。不撤的话，状态再变回来时会冷不防冒出一个早已过时的「确认」。
    private func withdrawStaleConfirmations() {
        let current = Dictionary(reports.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        confirming = confirming.filter { id, action in
            guard let report = current[id] else { return false }
            switch action {
            case .submit: return WeizhangPresentation.canSubmit(report)
            case .delete: return WeizhangPresentation.canDelete(report)
            }
        }
    }

    /// announceSubmitted 说一声哪些举报不见了：看着像是提交成功的（见 `WeizhangFormat.looksSubmitted`）。
    func announceSubmitted(before: [WeizhangReport], after: [WeizhangReport]) {
        let kept = Set(after.map(\.id))
        let moment = now()
        let count = before.filter {
            !kept.contains($0.id) && !deletedHere.contains($0.id) && WeizhangFormat.looksSubmitted($0, now: moment)
        }.count
        // 服务器已经查不到的就不必再记着：编号会被复用，以后同号的是另一条举报。
        deletedHere = deletedHere.filter { kept.contains($0) }
        guard count > 0 else { return }
        toasts.success(count == 1 ? WeizhangMessages.submittedOne : WeizhangMessages.submittedMany(count))
        onSubmitted?(count)
    }

    private func syncInterval() {
        polling?.interval = interval
    }

    // MARK: 本地的改动

    /// replace 用服务器回的最新状态换掉一条（比如刚请求了立即举报），并盯紧一分钟、马上再读一遍对一对。
    public func replace(_ report: WeizhangReport) async {
        reports = reports.map { $0.id == report.id ? report : $0 }
        fastUntil = now().addingTimeInterval(Self.fastWindow)
        syncInterval()
        await refresh()
    }

    /// drop 是在这里删掉了一条。
    public func drop(_ id: Int) {
        deletedHere.insert(id)
        reports.removeAll { $0.id == id }
    }

    /// add 是新保存了一条举报：先放进列表，再向服务器取一遍对一对。
    public func add(_ report: WeizhangReport) async {
        // 编号会被复用：新举报和之前在这里删掉的某条同号，但已经是另一条举报了。
        deletedHere.remove(report.id)
        if phase == .ready {
            reports = [report] + reports.filter { $0.id != report.id }
        }
        await refresh()
    }

    // MARK: 卡片上的操作

    /// tapSubmit 处理「立即举报」那个按钮的一次点击：第一下只是问一声，第二下才请求服务器马上提交。
    /// 提交与删除都不能反悔，所以各点两下；同一条举报同一时刻只问一件事，请求在途时按钮不响应。
    /// 失败时服务器的原话（比如「举报人资料还没填全」）最清楚，原样当提示，举报保持原样，要再来就从头问起。
    public func tapSubmit(_ report: WeizhangReport) async {
        let id = report.id
        guard busy[id] == nil, WeizhangPresentation.canSubmit(report) else { return }
        guard confirming[id] == .submit else {
            confirming[id] = .submit
            return
        }
        busy[id] = .submit
        let answered: WeizhangReport
        do {
            answered = try await api.submitReport(id: id)
        } catch {
            finishAction(id)
            if !(Task.isCancelled || error is CancellationError) { toasts.error(describeError(error)) }
            return
        }
        finishAction(id)
        toasts.success(WeizhangMessages.submitStarted)
        // 先结算再换：换掉之后还要等一次对账的读取，按钮不该为它一直转圈。
        await replace(answered)
    }

    /// tapDelete 处理「删除」按钮的一次点击：同样是第一下问、第二下删。正在提交的举报删不掉，点了没有反应。
    public func tapDelete(_ report: WeizhangReport) async {
        let id = report.id
        guard busy[id] == nil, WeizhangPresentation.canDelete(report) else { return }
        guard confirming[id] == .delete else {
            confirming[id] = .delete
            return
        }
        busy[id] = .delete
        do {
            try await api.removeReport(id: id)
        } catch {
            finishAction(id)
            if !(Task.isCancelled || error is CancellationError) { toasts.error(describeError(error)) }
            return
        }
        finishAction(id)
        drop(id)
        toasts.success(WeizhangMessages.deleted)
    }

    /// cancelConfirmation 是第一下之后改了主意：撤掉这条举报等着的确认。请求已经发出去就撤不回了。
    public func cancelConfirmation(_ id: Int) {
        guard busy[id] == nil else { return }
        confirming[id] = nil
    }

    private func finishAction(_ id: Int) {
        busy[id] = nil
        confirming[id] = nil
    }

    // MARK: 详情

    /// showDetail 打开一条举报的详情。
    public func showDetail(_ report: WeizhangReport) {
        viewingID = report.id
    }

    /// closeDetail 收起详情。
    public func closeDetail() {
        viewingID = nil
    }

    /// scheduleEdit 记下要在详情关掉之后编辑哪一条（须是待提交或失败）。
    public func scheduleEdit(_ report: WeizhangReport) {
        guard WeizhangPresentation.canEdit(report) else { return }
        pendingEditID = report.id
    }

    /// takePendingEdit 在详情弹层消失后取出待编辑的编号并清空。
    public func takePendingEdit() -> Int? {
        ReportEditNavigation.consumePendingEdit(pendingID: &pendingEditID)
    }

    /// applyUpdate 用服务器回的最新状态换掉列表里的一条（编辑保存之后）。
    public func applyUpdate(_ report: WeizhangReport) {
        reports = reports.map { $0.id == report.id ? report : $0 }
    }
}
