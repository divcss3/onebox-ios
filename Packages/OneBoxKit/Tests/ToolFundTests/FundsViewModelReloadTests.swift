import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 写操作成功之后详情页与持仓页要靠 `fund(id:)` 与 `reload()` 跟上服务器。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FundsViewModelReloadTests {
    private let preferences = uniquePreferences()

    private func make(_ api: ScriptedFundsAPI) -> FundsViewModel {
        FundsViewModel(api: api, preferences: preferences.preferences, clock: ManualClock())
    }

    @Test("fund(id:) 按编号取持仓里的基金：没读到之前、已归档的、不存在的都是 nil")
    func lookup() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        api.answer = {
            .success(samplePayload(funds: [sampleFund(id: 1), sampleFund(id: 2)], archived: [sampleArchived(id: 9)]))
        }
        let vm = make(api)
        #expect(vm.fund(id: 1) == nil)
        await vm.load()
        #expect(vm.fund(id: 2)?.id == 2)
        #expect(vm.fund(id: 9) == nil)
        #expect(vm.fund(id: 99) == nil)
    }

    @Test("写成功后重读不并入正在跑的那次：写之前发出的旧答案晚到，也不盖掉写之后的")
    func reloadDoesNotJoinTheReadInFlight() async {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let before = samplePayload(funds: [sampleFund(id: 1, shares: 100)])
        let after = samplePayload(funds: [sampleFund(id: 1, shares: 150)])
        api.answer = { [unowned api] in .success(api.calls == 1 ? before : after) }
        api.firstCallHold.isOn = true
        let vm = make(api)

        let poll = Task { await vm.refresh() }
        #expect(await eventually { api.firstCallHold.count == 1 })
        await vm.reload()
        #expect(vm.fund(id: 1)?.shares == 150)

        api.firstCallHold.release()
        await poll.value
        #expect(vm.fund(id: 1)?.shares == 150)
        #expect(api.calls == 2)
    }

    @Test("轮询正在读时写成功：重读自己再发一次，不并进被拦着的那次")
    func reloadDoesNotJoinThePollingRun() async throws {
        defer { preferences.cleanUp() }
        let api = ScriptedFundsAPI()
        let before = samplePayload(funds: [sampleFund(id: 1, shares: 100)])
        let after = samplePayload(funds: [sampleFund(id: 1, shares: 150)])
        api.answer = { [unowned api] in .success(api.calls == 1 ? before : after) }
        api.firstCallHold.isOn = true
        let vm = make(api)
        // 断言怎么收场都放走被拦着的读取、停掉轮询，别让测试悬在那里。
        defer {
            api.firstCallHold.release()
            vm.stop()
        }
        vm.start()
        try #require(await eventually { api.firstCallHold.count == 1 })
        let reloading = Task { await vm.reload() }
        try #require(await eventually { api.calls == 2 })
        await reloading.value
        #expect(vm.fund(id: 1)?.shares == 150)

        api.firstCallHold.release()
        await vm.refresh()
        #expect(vm.fund(id: 1)?.shares == 150)
    }
}
