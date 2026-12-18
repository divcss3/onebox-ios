import Foundation
import Observation
import OneBoxCore

/// BinanceCrossModel 管每个交易对的金叉死叉订阅。
@MainActor @Observable
public final class BinanceCrossModel {
    public private(set) var symbol = ""
    public private(set) var subscribed: String?
    public private(set) var isBusy = true
    public private(set) var failure = ""

    private let api: any BinanceCrossAPI
    private let gate = LatestGate()

    public init(api: any BinanceCrossAPI) {
        self.api = api
    }

    public func bind(symbol: String) {
        guard symbol != self.symbol else { return }
        self.symbol = symbol
        subscribed = nil
        isBusy = true
        failure = ""
        _ = gate.begin()
    }

    public func isOn(for interval: BinanceKlineInterval) -> Bool {
        subscribed == interval.rawValue
    }

    public func load() async {
        guard !symbol.isEmpty else { return }
        isBusy = true
        failure = ""
        let ticket = gate.begin()
        let result: Result<BinanceCrossSubscription, any Error>
        do { result = .success(try await api.cross(symbol: symbol)) } catch {
            result = .failure(error)
        }
        guard gate.isCurrent(ticket) else { return }
        isBusy = false
        if Task.isCancelled { return }
        switch result {
        case .success(let reply): subscribed = reply.interval
        case .failure(let error):
            subscribed = nil
            failure = describeError(error, fallback: BinanceMessages.crossReadFailed)
        }
    }

    @discardableResult
    public func save(_ target: String) -> Task<Void, Never>? {
        guard !symbol.isEmpty, !isBusy else { return nil }
        let before = subscribed
        subscribed = target
        isBusy = true
        failure = ""
        let ticket = gate.begin()
        return Task { await finishSaving(target, before: before, ticket: ticket) }
    }

    private func finishSaving(_ target: String, before: String?, ticket: LatestGate.Ticket) async {
        let result: Result<BinanceCrossSubscription, any Error>
        do { result = .success(try await api.setCross(symbol: symbol, interval: target)) } catch {
            result = .failure(error)
        }
        guard gate.isCurrent(ticket) else { return }
        isBusy = false
        switch result {
        case .success(let reply): subscribed = reply.interval
        case .failure(let error):
            subscribed = before
            failure = describeError(error, fallback: BinanceMessages.crossSaveFailed)
        }
    }
}
