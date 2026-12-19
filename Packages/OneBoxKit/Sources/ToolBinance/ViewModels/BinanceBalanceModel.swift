import Foundation
import Observation
import OneBoxCore

/// BinanceBalanceModel 管页面顶部的账户钱包总余额：读 `GET /api/binance/balance`，每分钟补读一次。
/// 钱包接口权重高（60），读失败只把原因留在卡片里，不拦着其他数据。
@MainActor @Observable
public final class BinanceBalanceModel {
    public static let interval: Duration = .seconds(60)

    public private(set) var balance: BinanceAccountBalance?
    public private(set) var error = ""

    private let api: any BinanceBalanceAPI
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(api: any BinanceBalanceAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    isolated deinit { polling?.stop() }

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

    public func pause() { polling?.pause() }
    public func resume() { polling?.resume() }

    public func refresh() async {
        if let polling { await polling.refresh() } else { await load() }
    }

    func load() async {
        let ticket = gate.begin()
        let reply: BinanceBalanceReply
        do {
            reply = try await api.balance()
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            guard gate.isCurrent(ticket) else { return }
            self.error = describeError(error)
            return
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        if let fresh = reply.balance { balance = fresh }
        error = reply.error
    }
}
