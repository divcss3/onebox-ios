import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// FundsViewModel 管持仓页的读取与轮询：每 5 分钟读一次列表与汇总（基金每天只有一个净值，读得再勤也没用），
/// 行为对齐 Web 的 `useFundPage.ts`：并发读取时只认最后发出的那一个，读失败而手里已经有数据就留着旧的。
/// 收益曲线（`FundHistoryModel`）跟着同一轮读：列表与曲线同时变（写操作之后、净值公布之后），一起读才不会各说各话。
@MainActor @Observable
public final class FundsViewModel {
    /// refreshInterval 是轮询间隔，与 Web 一致。
    public static let refreshInterval: Duration = .seconds(300)

    /// state 是持仓页的读取状态；有数据之后刷新失败不会回到失败态。
    public private(set) var state: LoadState<FundsPayload> = .loading
    /// refreshFailed 为真表示手里是旧数据：最近一次刷新没成。
    public private(set) var refreshFailed = false
    /// sort 与 holdingsOpen 是两个偏好，改了就记下来。
    public private(set) var sort: FundSort
    public private(set) var holdingsOpen: Bool

    /// history 是收益曲线的数据；与列表同一轮读取。
    public let history: FundHistoryModel?

    private let api: any FundsAPI
    private let preferences: FundPreferences
    private let clock: any Clock<Duration>
    /// generation 给每次读取编号：并发的两次读取里，只有最后发出的那一次能把结果写进页面。
    /// 写操作之后的重读与定时的轮询可能重叠，先发出的那一次读到的是写操作之前的数据。
    private var generation = 0
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        api: any FundsAPI, history: FundHistoryModel? = nil, preferences: FundPreferences = FundPreferences(),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.api = api
        self.history = history
        self.preferences = preferences
        self.clock = clock
        sort = preferences.readSort()
        holdingsOpen = preferences.readHoldingsOpen()
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// payload 是读到的数据；还没读到、或第一次就失败时是 nil。
    public var payload: FundsPayload? { state.value }

    /// sortedFunds 是按当前排序排好的持仓。
    public var sortedFunds: [Fund] {
        guard let payload else { return [] }
        return sort.sorted(payload.funds)
    }

    /// fund 按编号取持仓里的一只基金；不在持仓里（已归档、已删除）返回 nil。详情页靠它跟着重读的数据走。
    public func fund(id: Int) -> Fund? {
        payload?.funds.first { $0.id == id }
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每 5 分钟一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.refreshInterval, clock: clock) { [weak self] in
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

    /// refresh 立刻读一次并等它读完：「重试」与下拉刷新走它；已经有一次在跑就并入它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// reload 在写操作成功之后重读：不并入正在跑的那一次（它是写之前发出的，读到的是旧数据），重新发一次，旧的结果会被丢掉。
    public func reload() async {
        await load()
    }

    // MARK: 偏好

    /// pick 点了排序里的某一项：点正在用的在升降序间切换，点另一项默认降序。
    public func pick(_ field: FundSortField) {
        sort = sort.next(field)
        preferences.write(sort: sort)
    }

    public func setHoldingsOpen(_ open: Bool) {
        guard open != holdingsOpen else { return }
        holdingsOpen = open
        preferences.write(holdingsOpen: open)
    }

    // MARK: 读取

    /// load 读一轮：列表与曲线同时发出，都读完才算完（下拉刷新的转圈跟着它）。
    func load() async {
        async let curve: Void = loadHistory()
        await loadFunds()
        await curve
    }

    private func loadHistory() async {
        await history?.load()
    }

    /// loadFunds 读列表。取消不是失败（离开页面时请求会以各种错误收场）；晚于更新的一次发出的读取，结果直接丢掉。
    private func loadFunds() async {
        generation += 1
        let ticket = generation
        // 失败态下重读，先回到「正在加载…」，免得失败提示一直挂着；已有数据的保持原样，在后台刷新。
        state.restart()
        let result: Result<FundsPayload, any Error>
        do {
            result = .success(try await api.funds())
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            result = .failure(error)
        }
        if Task.isCancelled { return }
        guard ticket == generation else { return }
        let failed = state.finish(result)
        if refreshFailed != failed { refreshFailed = failed }
    }
}
