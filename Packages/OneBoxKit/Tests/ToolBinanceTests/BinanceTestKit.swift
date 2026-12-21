import Foundation
import OneBoxTestSupport

@testable import ToolBinance

func fixtureJSON(_ name: String) throws -> Data {
    try Fixture.data("binance/\(name)")
}

func decodeReply(_ name: String) throws -> BinanceReply {
    let envelope = try JSONDecoder().decode(FixtureEnvelope<BinanceReply>.self, from: fixtureJSON(name))
    return envelope.data
}

struct FixtureEnvelope<T: Decodable>: Decodable {
    let data: T
}

@MainActor
final class ScriptedBinanceAPI: BinanceAPI {
    var stateReply: Result<BinanceReply, Error> = .failure(URLError(.unknown))
    var balanceReply: Result<BinanceBalanceReply, Error> = .failure(URLError(.unknown))
    var balanceCalls = 0
    var lastOrder: BinanceOrderRequest?
    var lastClose: BinanceCloseRequest?
    var lastCloseLimit: BinanceCloseLimitRequest?
    var lastModify: BinanceModifyOrderRequest?
    var lastCancel: BinanceCancelRequest?
    var pairOrderRequests: [BinancePairOrderRequest] = []
    /// pairOrderReplies 依次回答排序请求；用完（或空着）就回 stateReply。
    var pairOrderReplies: [Result<BinanceReply, Error>] = []
    let pairOrderHold = Hold()

    func state() async throws -> BinanceReply { try stateReply.get() }
    func balance() async throws -> BinanceBalanceReply {
        balanceCalls += 1
        return try balanceReply.get()
    }
    func addPair(_ body: BinancePairWrite) async throws -> BinanceReply { try stateReply.get() }
    func updatePair(symbol: String, body: BinancePairPatch) async throws -> BinanceReply { try stateReply.get() }
    func deletePair(symbol: String) async throws -> BinanceReply { try stateReply.get() }
    func reorderPairs(_ body: BinancePairOrderRequest) async throws -> BinanceReply {
        pairOrderRequests.append(body)
        await pairOrderHold.wait()
        if !pairOrderReplies.isEmpty {
            return try pairOrderReplies.removeFirst().get()
        }
        return try stateReply.get()
    }
    func order(_ request: BinanceOrderRequest) async throws -> BinanceReply {
        lastOrder = request
        return try stateReply.get()
    }
    func close(_ request: BinanceCloseRequest) async throws -> BinanceReply {
        lastClose = request
        return try stateReply.get()
    }
    func closeLimit(_ request: BinanceCloseLimitRequest) async throws -> BinanceReply {
        lastCloseLimit = request
        return try stateReply.get()
    }
    func modify(_ request: BinanceModifyOrderRequest) async throws -> BinanceReply {
        lastModify = request
        return try stateReply.get()
    }
    func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply {
        lastCancel = request
        return try stateReply.get()
    }
}
