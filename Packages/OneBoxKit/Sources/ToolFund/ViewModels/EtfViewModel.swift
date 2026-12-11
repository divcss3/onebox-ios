import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// EtfViewModel 管「纳指 ETF」卡：读 `GET /api/fund/etf`、每 30 秒轮询一次、所选的排序。
/// 行为对齐 Web 的 `NasdaqEtf.vue`：并发读取时只认最后发出的那一个；读失败而手里已经有数据就留着旧的（标出「刷新失败」）；
/// 整块读不到才是失败态，部分基金缺的数只在对应的格子里写破折号。
@MainActor @Observable
public final class EtfViewModel {
    /// refreshInterval 是轮询间隔，与 Web 一致：后端把行情缓存 5 秒，页面在前台时半分钟取一次。
    public static let refreshInterval: Duration = .seconds(30)

    /// state 是读取状态；有数据之后刷新失败不会回到失败态。
    public private(set) var state: LoadState<EtfSnapshot> = .loading
    /// refreshFailed 为真表示手里是旧数据：最近一次刷新没成。
    public private(set) var refreshFailed = false
    /// isRefreshing 为真是点了标题旁的「刷新」之后、读完之前：按钮转圈。
    public private(set) var isRefreshing = false
    /// sort 是所选的排序，默认按含金量；只在页面里记着，不存盘（Web 同样）。
    public var sort: EtfSortKey = .real

    private let api: any FundEtfAPI
    private let clock: any Clock<Duration>
    private let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(api: any FundEtfAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// snapshot 是读到的结果；还没读到、或第一次就失败时是 nil。
    public var snapshot: EtfSnapshot? { state.value }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每 30 秒一次。已经在轮询就什么也不做。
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

    /// refresh 立刻读一次并等它读完：「刷新」「重试」与下拉刷新走它；已经有一次在跑就并入它。
    public func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    // MARK: 读取

    /// load 读一次。取消不是失败（离开页面时请求会以各种错误收场）；晚于更新的一次发出的读取，结果直接丢掉。
    func load() async {
        let ticket = gate.begin()
        // 失败态下重读，先回到「正在加载…」，免得失败提示一直挂着；已有数据的保持原样，在后台刷新。
        state.restart()
        let result: Result<EtfSnapshot, any Error>
        do {
            result = .success(try await api.etf())
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            result = .failure(error)
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        let failed = state.finish(result)
        if refreshFailed != failed { refreshFailed = failed }
    }
}
