import Foundation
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

    @Test func unreachableKeepsPairs() async throws {
        let api = ScriptedBinanceAPI()
        api.stateReply = .success(try decodeReply("state-unreachable.json"))
        let vm = BinanceViewModel(api: api)
        await vm.load()
        #expect(vm.pairs.count == 1)
        #expect(vm.state == nil)
        #expect(vm.writesBlocked == true)
    }
}
