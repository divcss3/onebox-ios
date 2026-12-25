import Foundation
import Observation
import OneBoxCore

/// BinanceSparkModel 管交易对卡片上的小折线图数据：按交易对读 5 分钟 K 线，
/// 页面可见时每 60 秒刷新一次；最新价不在这里轮询，由卡片把每 2 秒 `/state` 读到的最新价叠上去。
/// 美股合约在标的交易时段内按当前交易时段读（从时段开盘起）并在换盘时清空旧曲线；
/// 标的休市（NO_TRADING）时币安合约仍 24 小时交易，和其他合约一样读最近 144 个收盘价。
/// 读失败保留上一次；新出现的交易对和换盘的交易对立刻补读，删掉的交易对丢掉旧数据。
@MainActor @Observable
public final class BinanceSparkModel {
    /// refreshInterval 是整段 K 线序列的刷新间隔：5 分钟取一个点，60 秒重读已够；最新价另有 2 秒叠加。
    public static let refreshInterval: Duration = .seconds(60)
    /// pointCount 与 Web 的 `SPARK_POINTS` 一致。
    public static let pointCount = 144

    /// closes 按交易对存最近 144 个 5 分钟收盘价；还没读到就是没有这个键。
    public private(set) var closes: [String: [Double]] = [:]
    /// sessionSeries 按交易对存当前交易时段的序列；旧时段或读到新回答前的空档里没有这个键。
    private(set) var sessionSeries: [String: BinanceSpark.SessionBase] = [:]

    private let api: any BinanceKlineAPI
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    @ObservationIgnored private var symbols: [String] = []
    @ObservationIgnored private var sessions: [String: BinanceMarketSession] = [:]
    @ObservationIgnored private var sessionKeys: [String: String] = [:]
    @ObservationIgnored private var requestSeq: [String: Int] = [:]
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

    /// setPairs 换交易对列表与它们的交易时段：删掉的丢掉旧图；新出现的或换盘的立即补读。
    public func setPairs(_ next: [BinancePair]) {
        var map: [String: BinanceMarketSession] = [:]
        for pair in next {
            if let session = pair.session {
                map[pair.symbol] = session
            }
        }
        setSymbols(next.map(\.symbol), sessions: map)
    }

    /// setSymbols 换交易对列表（不带交易时段，按近 12 小时小图处理）。
    public func setSymbols(_ next: [String]) {
        setSymbols(next, sessions: [:])
    }

    /// setSymbols 换交易对列表与各自的交易时段：换盘时清掉旧曲线并让在途的旧回答作废。
    public func setSymbols(_ next: [String], sessions nextSessions: [String: BinanceMarketSession]) {
        let previousKeys = sessionKeys
        let keep = Set(next)
        var nextKeys: [String: String] = [:]
        for symbol in next {
            nextKeys[symbol] = BinanceSpark.sessionKey(nextSessions[symbol])
        }
        symbols = next
        sessions = nextSessions.filter { keep.contains($0.key) }
        sessionKeys = nextKeys

        var nextCloses = closes.filter { keep.contains($0.key) }
        var nextSeries = sessionSeries.filter { keep.contains($0.key) }
        var changed: [String] = []
        for symbol in next where previousKeys[symbol] != nextKeys[symbol] {
            changed.append(symbol)
            requestSeq[symbol, default: 0] += 1
            nextCloses.removeValue(forKey: symbol)
            nextSeries.removeValue(forKey: symbol)
        }
        closes = nextCloses
        sessionSeries = nextSeries

        guard polling != nil, !paused, !changed.isEmpty else { return }
        for symbol in changed {
            Task { [weak self] in
                guard let self else { return }
                await self.fetch(symbol)
            }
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
        guard symbols.contains(symbol) else { return }
        let session = sessions[symbol]
        let intraday = BinanceSpark.usesSessionChart(session) ? session : nil
        let key = BinanceSpark.sessionKey(session)
        requestSeq[symbol, default: 0] += 1
        let mine = requestSeq[symbol]!
        do {
            let reply = try await api.klines(
                symbol: symbol, interval: BinanceSpark.interval, from: intraday?.startTime)
            guard symbols.contains(symbol), !Task.isCancelled, requestSeq[symbol] == mine, sessionKeys[symbol] == key
            else {
                return
            }
            if let intraday {
                var next = sessionSeries
                next[symbol] = BinanceSpark.sessionBase(candles: reply.candles, session: intraday)
                sessionSeries = next
            } else {
                var next = closes
                next[symbol] = BinanceSpark.closes(reply.candles)
                closes = next
            }
        } catch is CancellationError {
            return
        } catch {
            // 小图只是辅助，读不到就保留上一次。
        }
    }
}
