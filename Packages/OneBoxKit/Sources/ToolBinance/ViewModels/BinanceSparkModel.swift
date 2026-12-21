import Foundation
import Observation
import OneBoxCore

/// BinanceSparkModel 管交易对卡片上的小折线图数据：按交易对读 15 分钟 K 线的最近 96 个收盘价，
/// 页面可见时每 60 秒刷新一次；最新价不在这里轮询，由卡片把每 2 秒 `/state` 读到的最新价叠到最后一个点上。
/// 读失败保留上一次；新出现的交易对立刻补读，删掉的交易对丢掉旧数据。
@MainActor @Observable
public final class BinanceSparkModel {
    /// refreshInterval 是整段 K 线序列的刷新间隔：15 分钟取一个点，60 秒重读已够；最新价另有 2 秒叠加。
    public static let refreshInterval: Duration = .seconds(60)
    /// pointCount 与 Web 的 `SPARK_POINTS` 一致。
    public static let pointCount = 96

    /// closes 按交易对存最近 96 个 15 分钟收盘价；还没读到就是没有这个键。
    public private(set) var closes: [String: [Double]] = [:]

    private let api: any BinanceKlineAPI
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    @ObservationIgnored private var symbols: [String] = []
    @ObservationIgnored private var paused = false

    public init(api: any BinanceKlineAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        polling?.stop()
    }

    /// start 开始轮询：立刻读一次，之后每分钟一次。已经在轮询就什么也不做。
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
    public func pause() {
        paused = true
        polling?.pause()
    }

    public func resume() {
        paused = false
        polling?.resume()
    }

    /// setSymbols 换交易对列表：删掉的丢掉旧图；新出现的在页面看得到时立刻补读，不等下一分钟。
    public func setSymbols(_ next: [String]) {
        let previous = symbols
        symbols = next
        let keep = Set(next)
        var pruned: [String: [Double]] = [:]
        for (symbol, values) in closes where keep.contains(symbol) {
            pruned[symbol] = values
        }
        if pruned.count != closes.count { closes = pruned }
        guard polling != nil, !paused, next.contains(where: { !previous.contains($0) }) else { return }
        Task { [weak self] in
            guard let self else { return }
            await self.refresh()
        }
    }

    /// refresh 立刻读一轮并等它读完；已经有一次在跑就并入它。
    public func refresh() async {
        if let polling {
            await polling.refresh()
        } else {
            await load()
        }
    }

    /// load 读一轮：每次按当时看得见的全部交易对读，期间新加进来的交易对也在这一轮补上；
    /// 单个交易对读不到只留着它上一次的图，不影响别的交易对。
    func load() async {
        let ticket = gate.begin()
        var attempted = Set<String>()
        while true {
            let targets = symbols.filter { !attempted.contains($0) }
            if targets.isEmpty { return }
            for symbol in targets {
                attempted.insert(symbol)
                await fetch(symbol)
                if Task.isCancelled || !gate.isCurrent(ticket) { return }
            }
        }
    }

    private func fetch(_ symbol: String) async {
        do {
            let reply = try await api.klines(symbol: symbol, interval: BinanceSpark.interval, from: nil)
            guard symbols.contains(symbol), !Task.isCancelled else { return }
            var next = closes
            next[symbol] = BinanceSpark.closes(reply.candles)
            closes = next
        } catch is CancellationError {
            return
        } catch {
            // 小图只是辅助，读不到就保留上一次。
        }
    }
}
