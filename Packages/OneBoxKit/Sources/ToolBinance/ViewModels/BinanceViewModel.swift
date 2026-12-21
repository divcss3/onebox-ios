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
    public var selectedTab: BinanceMainTab = .positions

    let api: any BinanceAPI
    private let toasts: ToastCenter
    private let clock: any Clock<Duration>
    let gate = LatestGate()
    @ObservationIgnored private var polling: PollingLoop?

    public init(
        api: any BinanceAPI, toasts: ToastCenter = ToastCenter(), clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.api = api
        self.toasts = toasts
        self.clock = clock
    }

    isolated deinit { polling?.stop() }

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
        pairs = reply.pairs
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
