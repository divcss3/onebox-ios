import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// RewardsViewModel 管微软积分页的读取、轮询与服务上的三个操作（运行、停止、应用变更），行为逐条对齐 Web 的 `RewardsView.vue`。
@MainActor @Observable
public final class RewardsViewModel {
    /// Action 是页面上能向服务发起的三件事。
    public enum Action: Sendable, Equatable { case run, stop, apply }

    /// busyInterval 与 idleInterval 是两次读总览之间的间隔：有任务在跑或服务在重启时刷得勤一些，平时一分钟内也能看到新状态。
    static let busyInterval: Duration = .seconds(4)
    static let idleInterval: Duration = .seconds(20)
    /// restartPatience 是等服务重启回来的耐心：重启通常几秒就好；万一一直等不到，到这个时间就不再写「正在重启」，让人看到真实状态。
    static let restartPatience: Duration = .seconds(90)

    /// load 是最近一次读总览的结果：读不到时没有旧内容就是失败，有旧内容就留着旧内容。
    public private(set) var load: LoadState<Overview> = .loading
    /// refreshFailed 为真表示上一次刷新失败、页面上的是更早取到的内容。
    public private(set) var refreshFailed = false
    /// busy 是正在等服务器回应的那件事：同一刻只会有一件，期间所有按钮都不可点。
    public private(set) var busy: Action?
    /// restarting 为真表示刚点了「应用变更」、在等服务重启回来。
    public private(set) var restarting = false
    /// removing 是正在删的那个账号的序号：同一刻只删一个，那一张卡的按钮置灰。
    public private(set) var removing: Int?

    let context: ToolContext
    let api: any RewardsAPI
    private let clock: any Clock<Duration>
    /// gate 让每次读取领一张票，只采用最新一次的结果：操作之后立刻重读，在它之前发出的那次慢响应不能把页面改回旧样子。
    private let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    @ObservationIgnored private var restartTimer: Task<Void, Never>?

    public init(context: ToolContext, api: (any RewardsAPI)? = nil, clock: any Clock<Duration> = ContinuousClock()) {
        self.context = context
        self.api = api ?? LiveRewardsAPI(client: context.api)
        self.clock = clock
    }

    /// 页面被整个换掉（切换应用、退出登录）时视图模型随之释放，轮询与重启计时都要跟着停：
    /// 根页面被二级页盖住时也会消失，那时轮询还得继续，所以停止不放在 `onDisappear` 里。
    isolated deinit {
        polling?.stop()
        restartTimer?.cancel()
    }

    // MARK: 读到的东西怎么看

    public var overview: Overview? { load.value }

    /// isSettling 为真时服务在重启：标题写「正在重启」，运行类按钮都不可点。
    public var isSettling: Bool {
        guard let service = overview?.service else { return false }
        return RewardsPresentation.isSettling(service, restarting: restarting)
    }

    /// isPending 为真时页面提示「账号有变更还没生效」；正在重启时不提示，重启本身就是在生效。
    public var isPending: Bool { (overview?.pendingApply ?? false) && !isSettling }

    /// canRun 说「立即运行」能不能点：服务连得上、不在重启、空闲、没有待应用的变更。
    public var canRun: Bool {
        guard let overview else { return false }
        return overview.service.reachable && !isSettling && overview.service.state == .idle && !overview.pendingApply
    }

    /// canApply 说「应用变更」能不能点：应用会重启服务，有任务在跑时不能。
    public var canApply: Bool {
        guard let service = overview?.service else { return false }
        return service.reachable && service.state == .idle
    }

    /// canRunOne 说账号行上的「运行」能不能点：比 `canRun` 多一条，别的操作正在进行时也不行。
    public var canRunOne: Bool {
        guard let overview else { return false }
        return overview.service.reachable && overview.service.state == .idle && !overview.pendingApply
            && !restarting && busy == nil
    }

    /// interval 是此刻该用的轮询间隔。
    var interval: Duration {
        let state = overview?.service.state
        let lively = restarting || state == .running || state == .starting || state == .stopping
        return lively ? Self.busyInterval : Self.idleInterval
    }

    private func syncInterval() { polling?.interval = interval }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后按忙闲换间隔。页面出现时调；已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: interval, clock: clock) { [weak self] in
            await self?.fetchOverview()
        }
        polling = loop
        loop.start()
    }

    /// stop 撤掉轮询并让还在路上的结果作废。
    public func stop() {
        polling?.stop()
        polling = nil
        gate.invalidate()
        restartTimer?.cancel()
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    /// refresh 立刻读一次并等它读完：下拉刷新与「重试」都走它。
    /// 在轮询里读（并入已经在跑的那一次），好让下拉刷新被取消时不连带取消读取。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await fetchOverview()
        }
    }

    /// retry 是第一次读失败后的「重试」：先回到「正在加载…」再读。
    public func retry() async {
        load.restart()
        await refresh()
    }

    // MARK: 读取

    /// fetchOverview 读一次总览并记进来。失败时保留上一次的数据并记下失败：服务重启期间失败几次是正常的，不把整页换成错误条。
    func fetchOverview() async {
        let ticket = gate.begin()
        let result: Result<Overview, any Error>
        do {
            result = .success(try await api.overview())
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        // 被取消（离开页面）时请求会以各种错误收场，不能当成「刷新失败」。
        guard gate.isCurrent(ticket), !Task.isCancelled else { return }
        refreshFailed = load.finish(result)
        if case .success(let next) = result, restarting, next.service.reachable, !next.pendingApply {
            stopRestarting()
        }
        syncInterval()
    }

    private func stopRestarting() {
        restartTimer?.cancel()
        restartTimer = nil
        restarting = false
        syncInterval()
    }

    // MARK: 操作

    /// act 做一件会改动服务的事：同一刻只做一件，已经有一件在做就什么也不发（连点两下只发一个请求）。
    /// 成功提示 `success`；失败由 `perform` 弹服务器的原话，页面保持原样。成功才返回 true。
    private func act(_ next: Action, success: String, _ work: () async throws -> Void) async -> Bool {
        guard busy == nil else { return false }
        busy = next
        let done = await context.perform(work) != nil
        busy = nil
        if done { context.toasts.success(success) }
        return done
    }

    /// run 立即运行；`account` 为空是全部账号，否则只跑它。成功后立刻重读，页面马上变成「正在运行」。
    public func run(account: Account? = nil) async {
        let message = account.map { RewardsMessages.runStartedFor($0.email) } ?? RewardsMessages.runStarted
        guard await act(.run, success: message, { try await self.api.run(accountIndex: account?.index) }) else {
            return
        }
        await fetchOverview()
    }

    /// stopRun 让正在跑的任务停下。
    public func stopRun() async {
        guard await act(.stop, success: RewardsMessages.stopRequested, { try await self.api.stop() }) else { return }
        await fetchOverview()
    }

    /// apply 让服务重启、按新的账号运行：之后页面进入「正在重启」，直到读到服务回来且没有待应用的变更，或耐心用完。
    public func apply() async {
        guard await act(.apply, success: RewardsMessages.applyRequested, { try await self.api.apply() }) else {
            return
        }
        restarting = true
        restartTimer?.cancel()
        let clock = clock
        restartTimer = Task { [weak self] in
            try? await clock.sleep(for: Self.restartPatience)
            guard !Task.isCancelled else { return }
            self?.stopRestarting()
        }
        syncInterval()
        await fetchOverview()
    }

    // MARK: 账号与计划

    /// makeAccountForm 造一份账号表单：`account` 为空是新增。保存成功后页面在本地先标出账号与「待应用」，再去读真实状态。
    public func makeAccountForm(for account: Account?) -> AccountFormModel {
        AccountFormModel(account: account, api: api, toasts: context.toasts) { [weak self] saved, created in
            self?.accountSaved(saved, created: created)
        }
    }

    /// makeScheduleEditor 造一份定时表单；总览里没有计划（还没读到）时不给。
    public func makeScheduleEditor() -> ScheduleEditorModel? {
        guard let schedule = overview?.schedule else { return nil }
        return ScheduleEditorModel(schedule: schedule, api: api, toasts: context.toasts) { [weak self] saved in
            self?.scheduleSaved(saved)
        }
    }

    /// remove 删一个账号，确认之后才调用。失败由 `perform` 弹服务器的原话，列表保持原样。
    public func remove(_ account: Account) async {
        guard removing == nil else { return }
        removing = account.index
        let done = await context.perform { try await self.api.deleteAccount(index: account.index) } != nil
        removing = nil
        guard done else { return }
        patch { current in
            current.accounts.removeAll { $0.index == account.index }
            current.pendingApply = true
        }
        context.toasts.success(RewardsMessages.accountDeleted)
        refetch()
    }

    /// accountSaved 在账号保存之后更新页面：新增的排在最后，修改的换成服务器回的样子并保留它原来的统计（回应里没有统计）。
    func accountSaved(_ saved: Account, created: Bool) {
        patch { current in
            if created {
                current.accounts.append(saved)
            } else {
                current.accounts = current.accounts.map { item in
                    guard item.index == saved.index else { return item }
                    var merged = saved
                    merged.stats = item.stats
                    return merged
                }
            }
            current.pendingApply = true
        }
        refetch()
    }

    /// scheduleSaved 在定时保存之后更新页面。保存的回应不含容器自带 cron 的现状（关闭计划时连不上容器也照样保存），
    /// 所以随后再读一次总览，让页面如实说它是否还开着。
    func scheduleSaved(_ saved: Schedule) {
        patch { $0.schedule = saved }
        refetch()
    }

    /// patch 在本地先改一下读到的总览：账号文件已经变了但服务还没重启，页面不必等下一次轮询才反映。
    private func patch(_ change: (inout Overview) -> Void) {
        guard case .loaded(var current) = load else { return }
        change(&current)
        load = .loaded(current)
    }

    /// refetch 在本地改过之后去读一次真实状态，不等它读完。在它之前发出、还没回来的读取作废，免得把刚做的改动盖回去。
    private func refetch() {
        gate.invalidate()
        Task { [weak self] in await self?.fetchOverview() }
    }
}
