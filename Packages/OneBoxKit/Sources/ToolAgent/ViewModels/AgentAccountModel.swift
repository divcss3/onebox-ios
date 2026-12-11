import Foundation
import Observation
import OneBoxCore

/// AgentAccountModel 管两家服务商的账户读数：DeepSeek 的余额与 OpenRouter 免费模型今天的剩余次数，各 60 秒读一次。
/// 行为对齐 Web 的 `AgentView.vue`：它们只是个参考（服务器那头还缓存着 30 秒），读不到就沿用上一次的、不提醒；
/// 余额是 DeepSeek 账户的，确知当前对话是 OpenRouter 的才不读；剩余次数是 OpenRouter 的，确知是 DeepSeek 的才不读；
/// 还不知道是谁的（刚打开、列表还没回来）时两样都读，免得知道以后还要多等一轮。
@MainActor @Observable
public final class AgentAccountModel {
    public static let interval: Duration = .seconds(60)

    /// balance 与 quota 是最后一次读到的读数；还没读到过是 nil。
    public private(set) var balance: AgentBalance?
    public private(set) var quota: AgentQuota?

    private let api: any AgentAccountAPI
    private let clock: any Clock<Duration>
    let balanceGate = LatestGate()
    let quotaGate = LatestGate()
    @ObservationIgnored private var balanceLoop: PollingLoop?
    @ObservationIgnored private var quotaLoop: PollingLoop?
    /// readsBalance 与 readsQuota 说明此刻该不该读；由 `follow(provider:)` 按当前对话用的服务商决定。
    @ObservationIgnored private var readsBalance = true
    @ObservationIgnored private var readsQuota = true

    public init(api: any AgentAccountAPI, clock: any Clock<Duration> = ContinuousClock()) {
        self.api = api
        self.clock = clock
    }

    /// 页面被换掉时视图模型随之释放，轮询要跟着停。
    isolated deinit {
        balanceLoop?.stop()
        quotaLoop?.stop()
    }

    /// follow 告诉它当前对话用哪家服务商（还不知道是 nil）：不相干的那份读数不再读，也不再轮询。
    public func follow(provider: AgentProvider?) {
        readsBalance = provider != .openrouter
        readsQuota = provider != .deepseek
        balanceLoop?.interval = readsBalance ? Self.interval : nil
        quotaLoop?.interval = readsQuota ? Self.interval : nil
    }

    // MARK: 轮询

    /// start 开始轮询：各立刻读一次（不相干的那份除外）。已经在轮询就什么也不做。
    public func start() {
        guard balanceLoop == nil else { return }
        let balances = PollingLoop(interval: readsBalance ? Self.interval : nil, clock: clock) { [weak self] in
            await self?.loadBalance()
        }
        let quotas = PollingLoop(interval: readsQuota ? Self.interval : nil, clock: clock) { [weak self] in
            await self?.loadQuota()
        }
        balanceLoop = balances
        quotaLoop = quotas
        balances.start()
        quotas.start()
    }

    public func stop() {
        balanceLoop?.stop()
        quotaLoop?.stop()
        balanceLoop = nil
        quotaLoop = nil
    }

    /// pause 与 resume 对应应用进入后台与回到前台：后台不轮询，回来立刻补读一次。
    public func pause() {
        balanceLoop?.pause()
        quotaLoop?.pause()
    }

    public func resume() {
        balanceLoop?.resume()
        quotaLoop?.resume()
    }

    /// refresh 立刻把两份读数各读一次并等读完：回复结束时（那时余额与次数才变）与下拉刷新走它。
    public func refresh() async {
        async let balances: Void = refreshBalance()
        async let quotas: Void = refreshQuota()
        _ = await (balances, quotas)
    }

    func refreshBalance() async {
        if let balanceLoop {
            await balanceLoop.refresh()
        } else {
            await loadBalance()
        }
    }

    func refreshQuota() async {
        if let quotaLoop {
            await quotaLoop.refresh()
        } else {
            await loadQuota()
        }
    }

    // MARK: 读取

    /// loadBalance 读一次余额。不相干的对话不读；读不到沿用上一次的；晚于更新的一次发出的读取，结果直接丢掉。
    func loadBalance() async {
        guard readsBalance else { return }
        let ticket = balanceGate.begin()
        let fresh: AgentBalance
        do {
            fresh = try await api.balance()
        } catch {
            // 余额只是参考，一次网络抖动不值得提醒；取消（离开页面）也走这里。
            return
        }
        if Task.isCancelled { return }
        guard balanceGate.isCurrent(ticket) else { return }
        balance = fresh
    }

    /// loadQuota 读一次剩余次数，规矩同 `loadBalance`。
    func loadQuota() async {
        guard readsQuota else { return }
        let ticket = quotaGate.begin()
        let fresh: AgentQuota
        do {
            fresh = try await api.quota()
        } catch {
            return
        }
        if Task.isCancelled { return }
        guard quotaGate.isCurrent(ticket) else { return }
        quota = fresh
    }
}
