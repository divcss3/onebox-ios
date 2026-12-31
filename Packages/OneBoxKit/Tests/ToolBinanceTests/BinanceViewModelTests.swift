import Foundation
import OneBoxTestSupport
import Testing

@testable import ToolBinance

@Suite(.timeLimit(.minutes(1))) @MainActor struct BinanceViewModelTests {
    @Test func applyStoresPairsAndPositions() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state.json"))
        let vm = BinanceViewModel(api: api)
        await vm.load()
        #expect(vm.pairs.count == 4)
        #expect(vm.positions.count == 2)
        #expect(vm.writesBlocked == false)
    }

    @Test func staleBlocksWrites() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state-stale.json"))
        let vm = BinanceViewModel(api: api)
        await vm.load()
        #expect(vm.writesBlocked == true)
    }

    @Test func closeLimitAndModifyForwardRequests() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state.json"))
        let vm = BinanceViewModel(api: api)
        let orderError = await vm.order(
            BinanceOrderRequest(symbol: "QQQUSDT", side: .long, qty: "2.5"), done: BinanceMessages.orderedLong)
        #expect(orderError == nil)
        #expect(api.lastOrder?.qty == "2.5")
        let closeError = await vm.closeLimit(
            BinanceCloseLimitRequest(symbol: "QQQUSDT", side: .long, price: "507.00", qty: "5"))
        #expect(closeError == nil)
        #expect(api.lastCloseLimit?.qty == "5")
        let modifyError = await vm.modify(
            BinanceModifyOrderRequest(symbol: "QQQUSDT", id: "o123456", price: "508.00", qty: "8"))
        #expect(modifyError == nil)
        #expect(api.lastModify?.id == "o123456")
        let stopError = await vm.setStopLoss(
            BinanceStopLossRequest(symbol: "QQQUSDT", side: .long, lossAmount: -100))
        #expect(stopError == nil)
        #expect(api.lastStopLoss?.lossAmount == -100)
        #expect(api.lastStopLoss?.side == .long)
    }

    @Test func failedOrderReturnsReasonSoTheSheetStaysOpen() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .failure(URLError(.timedOut))
        let vm = BinanceViewModel(api: api)
        let orderError = await vm.order(
            BinanceOrderRequest(symbol: "QQQUSDT", side: .short, qty: "2.5"), done: BinanceMessages.orderedShort)
        #expect(orderError != nil)
    }

    @Test func unreachableKeepsPairs() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state-unreachable.json"))
        let vm = BinanceViewModel(api: api)
        await vm.load()
        #expect(vm.pairs.count == 1)
        #expect(vm.state == nil)
        #expect(vm.writesBlocked == true)
    }

    @Test func returningFromBackgroundCancelsTheStalePollAndRefreshesWithoutFailure() async throws {
        let api = ScriptedBinanceAPI()
        let reply = try decodeReply("state.json")
        let gate = AsyncStream<Void>.makeStream()
        api.stateHandler = {
            if api.stateCalls == 1 {
                for await _ in gate.stream { break }
                try Task.checkCancellation()
            }
            return reply
        }
        let clock = ManualClock()
        let vm = BinanceViewModel(api: api, clock: clock)
        vm.start()
        #expect(await eventually { api.stateCalls == 1 })

        vm.pause()
        vm.resume()
        #expect(await eventually { api.stateCalls == 2 && vm.state != nil })
        #expect(vm.failure.isEmpty, "后台挂起的那次请求不该被记成刷新失败")
    }
}
