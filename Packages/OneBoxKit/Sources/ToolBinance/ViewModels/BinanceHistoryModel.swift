import Foundation
import Observation
import OneBoxCore

/// BinanceHistoryModel 管日历要的逐日历史：读 `GET /api/binance/history`，每分钟补读一次。
/// 行为对齐 Web 的 `BinanceView.vue`：历史来自 OneBox 的本地账本、和云服务连不连得上无关，也不是下单要用的数据，
/// 所以读不到（或账本还没开始记账）就留着上一份，下一轮再读，不打扰别的；并发读取时只认最后发出的那一个。
@MainActor @Observable
public final class BinanceHistoryModel {
    /// interval 是两次读取的间隔：历史只在有新的收入流水时才变，另有「累计盈亏变了就立刻重读」（`noteTotal`），
    /// 这里只是兜底（比如过了北京零点，「今天」换了一天）。
    public static let interval: Duration = .seconds(60)

    /// history 是最后一次读到的历史；还没读到、或账本还没开始记账时是 nil。
    public private(set) var history: BinanceHistory?

    private let api: any BinanceHistoryAPI
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    /// lastTotal 是上一次见到的累计净盈亏，用来认出「变了」。
    @ObservationIgnored private var lastTotal: Double?

    public init(api: any BinanceHistoryAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    // MARK: 轮询

    /// start 开始轮询：立刻读一次，之后每分钟一次。已经在轮询就什么也不做。
    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.interval, clock: clock) { [weak self] in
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

    /// noteTotal 登记最新的累计净盈亏。它变了，说明有新的流水进了账本（平仓、手续费、资金费），日历马上重读，不等下一轮；
    /// 第一次见到的不算「变」，那时日历自己也在第一次读取。
    public func noteTotal(_ total: Double) {
        let previous = lastTotal
        lastTotal = total
        guard let previous, previous != total else { return }
        Task { await refresh() }
    }

    // MARK: 读取

    /// load 读一次。读不到就留着上一份；晚于更新的一次发出的读取，结果直接丢掉；回应里没有历史（账本还没开始）也不撤掉旧的。
    func load() async {
        let ticket = gate.begin()
        let reply: BinanceHistoryReply
        do {
            reply = try await api.history()
        } catch {
            // 日历不是下单要用的数据：这次读不到，留着上一份，下一轮再读。取消（离开页面）也走这里。
            return
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        if let fresh = reply.history { history = fresh }
    }
}
