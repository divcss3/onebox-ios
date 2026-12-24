import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolBinance

@Suite(.timeLimit(.minutes(1))) @MainActor struct BinancePairOrderTests {
    @Test func requestEncodesSymbolsAndHelperKeepsUnknownPairsAtTheEnd() throws {
        let data = try JSONEncoder().encode(BinancePairOrderRequest(symbols: ["BTCUSDT", "QQQUSDT"]))
        #expect(String(decoding: data, as: UTF8.self) == #"{"symbols":["BTCUSDT","QQQUSDT"]}"#)

        let reply = try decodeReply("state.json")
        let symbols = reply.pairs.map(\.symbol)
        let ordered = BinancePairOrder.ordered(reply.pairs, symbols: ["SOLUSDT", "NOPEUSDT", "QQQUSDT"])
        #expect(ordered.map(\.symbol) == ["SOLUSDT", "QQQUSDT", "ANTUSDT", "BTCUSDT"])
        #expect(symbols == ["QQQUSDT", "ANTUSDT", "BTCUSDT", "SOLUSDT"])
    }

    @Test func movePairsOptimisticallyAndSendsFullOrder() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state.json"))
        api.pairOrderReplies = [.success(try decodeReply("state-reordered.json"))]
        let vm = BinanceViewModel(api: api)
        await vm.load()

        vm.movePair(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        #expect(vm.pairs.map(\.symbol) == ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"])
        #expect(await eventually { api.pairOrderRequests.count == 1 })
        #expect(
            api.pairOrderRequests.first
                == BinancePairOrderRequest(
                    symbols: ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"]))
        #expect(
            await eventually {
                vm.pairs.map(\.symbol) == ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"] && vm.pairOrderError == ""
            })
    }

    @Test func continuousMovesCoalesceAndStalePollKeepsThePendingOrder() async throws {
        let api = ScriptedBinanceAPI()
        let original = try decodeReply("state.json")
        let first = try decodeReply("state-reordered.json")
        let second = try decodeReply("state-reordered-2.json")
        api.stateReply = .success(original)
        api.pairOrderReplies = [.success(first), .success(second)]
        api.pairOrderHold.isOn = true
        let vm = BinanceViewModel(api: api)
        await vm.load()

        vm.movePair(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        let firstOrder = ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"]
        #expect(await eventually { api.pairOrderRequests.count == 1 && api.pairOrderHold.count == 1 })

        await vm.load()
        #expect(vm.pairs.map(\.symbol) == firstOrder, "轮询的旧顺序不能冲掉还没保存好的本地顺序")

        vm.movePair(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        let secondOrder = ["QQQUSDT", "BTCUSDT", "ANTUSDT", "SOLUSDT"]
        #expect(vm.pairs.map(\.symbol) == secondOrder)

        api.pairOrderHold.isOn = false
        api.pairOrderHold.release()
        #expect(await eventually { api.pairOrderRequests.count == 2 })
        #expect(api.pairOrderRequests.map(\.symbols) == [firstOrder, secondOrder])
        #expect(await eventually { vm.pairs.map(\.symbol) == secondOrder && vm.pairOrderError == "" })
    }

    @Test func failedSaveRollsBackToConfirmedOrderAndShowsReason() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state.json"))
        api.pairOrderReplies = [.failure(ApiError(status: 409, message: "交易对列表已经变化，请刷新后再排序"))]
        let vm = BinanceViewModel(api: api)
        await vm.load()
        let confirmed = vm.pairs.map(\.symbol)
        api.stateReply = .failure(URLError(.notConnectedToInternet))

        vm.movePair(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        #expect(vm.pairs.map(\.symbol) == ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"])
        #expect(await eventually { vm.pairOrderError == "交易对列表已经变化，请刷新后再排序" })
        #expect(vm.pairs.map(\.symbol) == confirmed)

        vm.clearPairOrderError()
        #expect(vm.pairOrderError == "")
    }

    @Test func reorderedUsesFinalIndices() throws {
        let pairs = try decodeReply("state.json").pairs
        #expect(
            BinancePairOrder.reordered(pairs, from: 0, to: 2).map(\.symbol) == [
                "ANTUSDT", "BTCUSDT", "QQQUSDT", "SOLUSDT",
            ])
        #expect(
            BinancePairOrder.reordered(pairs, from: 3, to: 1).map(\.symbol) == [
                "QQQUSDT", "SOLUSDT", "ANTUSDT", "BTCUSDT",
            ])
        #expect(BinancePairOrder.reordered(pairs, from: 1, to: 1).map(\.symbol) == pairs.map(\.symbol))
    }

    @Test func pairListShowsFourAndCountsTheRest() throws {
        let four = try decodeReply("state.json").pairs
        #expect(BinancePairList.visible(four, expanded: false).count == 4)
        #expect(BinancePairList.remaining(four) == 0)
        let five = try decodeReply("state-extra.json").pairs
        #expect(five.count == 5)
        #expect(
            BinancePairList.visible(five, expanded: false).map(\.symbol) == [
                "QQQUSDT", "ANTUSDT", "BTCUSDT", "SOLUSDT",
            ])
        #expect(BinancePairList.remaining(five) == 1)
        #expect(BinancePairList.visible(five, expanded: true).count == 5)
    }

    @Test func reorderPairsSendsExplicitOrder() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state.json"))
        api.pairOrderReplies = [.success(try decodeReply("state-reordered.json"))]
        let vm = BinanceViewModel(api: api)
        await vm.load()
        vm.reorderPairs(["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"])
        #expect(vm.pairs.map(\.symbol) == ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"])
        #expect(await eventually { api.pairOrderRequests.count == 1 })
        #expect(
            api.pairOrderRequests.first
                == BinancePairOrderRequest(symbols: ["ANTUSDT", "QQQUSDT", "BTCUSDT", "SOLUSDT"]))
    }

    @Test func singlePairDoesNotMoveOrSend() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state-flat.json"))
        let vm = BinanceViewModel(api: api)
        await vm.load()
        vm.movePair(fromOffsets: IndexSet(integer: 0), toOffset: 0)
        #expect(api.pairOrderRequests.isEmpty)
        #expect(vm.pairs.map(\.symbol) == ["QQQUSDT"])
    }
}
