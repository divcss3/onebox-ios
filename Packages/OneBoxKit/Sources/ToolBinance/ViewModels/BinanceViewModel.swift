import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// BinanceBusy 是正在进行的一次写操作。
public enum BinanceBusy: String, Sendable, Equatable {
    case order
    case close
    case cancel
    case pair
    case modify
    case stopLoss
}

/// BinanceMainTab 是「持有仓位 / 当前委托」分段。
public enum BinanceMainTab: String, Sendable, CaseIterable {
    case positions
    case orders
}

@MainActor @Observable
public final class BinanceViewModel {
    public static let pollInterval: Duration = .seconds(2)

    public private(set) var pairs: [BinancePair] = []
    public private(set) var state: BinanceAccountState?
    public private(set) var stats: BinanceStats?
    public private(set) var link: BinanceLink?
    public private(set) var failure = ""
    public private(set) var busy: BinanceBusy?
    public private(set) var uncertain = ""
    public private(set) var pairOrderError = ""
    public var selectedTab: BinanceMainTab = .positions

    let api: any BinanceAPI
    private let toasts: ToastCenter
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?
    // 排序是乐观更新：pending 是本地想排成的顺序（还没被服务端确认），confirmed 是最近一次服务端给的顺序，失败就退回它。
    @ObservationIgnored private var pairOrderPending: [String]?
    @ObservationIgnored private var pairOrderQueue: [String]?
    @ObservationIgnored private var pairOrderSaving = false
    @ObservationIgnored private var confirmedPairOrder: [String] = []
    @ObservationIgnored private var pairOrderTask: Task<Void, Never>?

    public init(
        api: any BinanceAPI, toasts: ToastCenter = ToastCenter(), clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.api = api
        self.toasts = toasts
        self.clock = clock
    }

    isolated deinit {
        polling?.stop()
        pairOrderTask?.cancel()
    }

    public var isDegraded: Bool {
        !failure.isEmpty || (link.map { $0.status != BinanceLink.ok } ?? false)
    }

    public var writesBlocked: Bool {
        guard failure.isEmpty, link?.status == BinanceLink.ok else { return true }
        guard let state else { return true }
        if state.stale { return true }
        if state.problem != nil { return true }
        return false
    }

    public var blockReason: String {
        if !failure.isEmpty { return failure }
        if link?.status != BinanceLink.ok { return BinanceMessages.blockedReason }
        if state?.stale == true { return BinanceMessages.staleQuote }
        if let problem = state?.problem { return problem.message }
        return BinanceMessages.blockedReason
    }

    public var positions: [BinancePosition] { state?.positions ?? [] }
    public var orders: [BinanceOrder] { state?.orders ?? [] }

    public var isLoading: Bool { pairs.isEmpty && state == nil && link == nil && failure.isEmpty }

    public func start() {
        guard polling == nil else { return }
        let loop = PollingLoop(interval: Self.pollInterval, clock: clock) { [weak self] in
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
        let result: Result<BinanceReply, any Error>
        do { result = .success(try await api.state()) } catch is CancellationError { return } catch {
            result = .failure(error)
        }
        if Task.isCancelled { return }
        guard gate.isCurrent(ticket) else { return }
        switch result {
        case .success(let reply): apply(reply)
        case .failure(let error): failure = describeError(error)
        }
    }

    func apply(_ reply: BinanceReply) {
        failure = ""
        link = reply.link
        confirmedPairOrder = reply.pairs.map(\.symbol)
        if let pending = pairOrderPending {
            pairs = BinancePairOrder.ordered(reply.pairs, symbols: pending)
        } else {
            pairs = reply.pairs
        }
        if let stats = reply.stats { self.stats = stats }
        if reply.link.status == BinanceLink.notConfigured || reply.link.status == BinanceLink.invalidConfig {
            state = nil
        } else if let account = reply.state {
            state = account
        }
    }

    /// order 交回失败原因；nil 表示下单成功，调用方据此关掉下单弹层，失败时把弹层与输入留着。
    @discardableResult
    public func order(_ request: BinanceOrderRequest, done: String) async -> String? {
        await perform(.order, done: done) { try await $0.order(request) }
    }

    public func close(_ request: BinanceCloseRequest) async {
        _ = await perform(.close, done: BinanceMessages.closed) { try await $0.close(request) }
    }

    public func closeLimit(_ request: BinanceCloseLimitRequest) async -> String? {
        await perform(.close, done: BinanceMessages.closed) { try await $0.closeLimit(request) }
    }

    public func modify(_ request: BinanceModifyOrderRequest) async -> String? {
        await perform(.modify, done: BinanceMessages.orderModified) { try await $0.modify(request) }
    }

    public func setStopLoss(_ request: BinanceStopLossRequest) async -> String? {
        let done = request.lossAmount == 0 ? BinanceMessages.stopLossCleared : BinanceMessages.stopLossSaved
        return await perform(.stopLoss, done: done) { try await $0.setStopLoss(request) }
    }

    public func cancel(_ request: BinanceCancelRequest) async {
        _ = await perform(.cancel, done: BinanceMessages.cancelled) { try await $0.cancel(request) }
    }

    public func addPair(_ body: BinancePairWrite) async -> String? {
        await pairWrite(done: BinanceMessages.pairAdded) { try await $0.addPair(body) }
    }

    public func updatePair(symbol: String, body: BinancePairPatch) async -> String? {
        await pairWrite(done: BinanceMessages.pairSaved) { try await $0.updatePair(symbol: symbol, body: body) }
    }

    public func deletePair(symbol: String) async -> String? {
        await pairWrite(done: BinanceMessages.pairDeleted) { try await $0.deletePair(symbol: symbol) }
    }

    public func clearPairOrderError() { pairOrderError = "" }

    /// movePair 把本地顺序改到 List 的 toOffset 处，再交给 reorderPairs 乐观保存。
    public func movePair(fromOffsets: IndexSet, toOffset: Int) {
        guard pairs.count > 1 else { return }
        let next = BinancePairOrder.move(fromOffsets: fromOffsets, toOffset: toOffset, in: pairs)
        reorderPairs(next.map(\.symbol))
    }

    /// reorderPairs 按给定顺序乐观更新并排队保存；连续拖动只保留最后一份待保存顺序，失败恢复成最近确认的顺序。
    public func reorderPairs(_ symbols: [String]) {
        guard pairs.count > 1, symbols.count == pairs.count else { return }
        guard symbols != pairs.map(\.symbol) else { return }
        pairOrderError = ""
        pairs = BinancePairOrder.ordered(pairs, symbols: symbols)
        pairOrderPending = symbols
        pairOrderQueue = symbols
        guard !pairOrderSaving else { return }
        pairOrderSaving = true
        pairOrderTask = Task<Void, Never> { [weak self] in
            await self?.drainPairOrders()
        }
    }

    private func drainPairOrders() async {
        defer {
            pairOrderSaving = false
            pairOrderTask = nil
        }
        while let next = pairOrderQueue {
            pairOrderQueue = nil
            do {
                let reply = try await api.reorderPairs(BinancePairOrderRequest(symbols: next))
                _ = gate.begin()
                pairOrderPending = pairOrderQueue
                apply(reply)
            } catch is CancellationError {
                break
            } catch {
                pairOrderQueue = nil
                pairOrderPending = nil
                let fallback = confirmedPairOrder.isEmpty ? pairs.map(\.symbol) : confirmedPairOrder
                pairs = BinancePairOrder.ordered(pairs, symbols: fallback)
                pairOrderError = describeError(error)
                await load()
                break
            }
        }
    }

    public func dismissUncertainty() { uncertain = "" }

    @discardableResult
    private func perform(
        _ kind: BinanceBusy, done: String, task: (any BinanceTradeAPI) async throws -> BinanceReply
    ) async -> String? {
        guard busy == nil else { return nil }
        busy = kind
        defer { busy = nil }
        do {
            let reply = try await task(api)
            _ = gate.begin()
            apply(reply)
            uncertain = ""
            toasts.success(done)
            return nil
        } catch {
            let message = describeError(error)
            if !(error is CancellationError), !isGateRefusal(error) {
                toasts.error(message)
            }
            let doubt = BinanceDoubt.message(for: error)
            if !doubt.isEmpty { uncertain = doubt }
            await load()
            return message
        }
    }

    private func pairWrite(
        done: String, task: (any BinanceStateAPI) async throws -> BinanceReply
    ) async -> String? {
        guard busy == nil else { return nil }
        busy = .pair
        defer { busy = nil }
        do {
            let reply = try await task(api)
            _ = gate.begin()
            apply(reply)
            toasts.success(done)
            return nil
        } catch {
            return describeError(error)
        }
    }
}
