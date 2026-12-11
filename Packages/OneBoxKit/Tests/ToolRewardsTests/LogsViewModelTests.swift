import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 日志页的读取：进来才读、最新的在最上面、失败就地写原因、同一刻只发一个请求，逐条对应 Web 的 `LogPanel.test.ts`。
/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LogsViewModelTests {
    private func make(_ api: ScriptedRewardsAPI) -> LogsViewModel {
        LogsViewModel(api: api)
    }

    private func scripted(_ result: Result<[LogEntry], ApiError>) -> ScriptedRewardsAPI {
        let api = ScriptedRewardsAPI()
        api.logsResult = result
        return api
    }

    @Test("进来之前什么都没读：是「正在加载」，没有请求")
    func nothingBeforeLoading() {
        let api = scripted(.success([sampleLog(1)]))
        let model = make(api)
        #expect(model.state.isLoading)
        #expect(!model.isLoading)
        #expect(!model.refreshFailed)
        #expect(api.logsCalls == 0)
    }

    @Test("读到的日志倒过来放：接口按旧到新给，页面里最新的在最上面")
    func newestFirst() async {
        let model = make(scripted(.success([sampleLog(1), sampleLog(2), sampleLog(3)])))
        await model.load()
        #expect(model.state.value?.map(\.id) == [3, 2, 1])
        #expect(!model.refreshFailed)
        #expect(!model.isLoading)
    }

    @Test("没有日志：读到的是空列表，不是失败")
    func emptyIsNotAFailure() async {
        let model = make(scripted(.success([])))
        await model.load()
        #expect(model.state.value?.isEmpty == true)
        #expect(model.state.failureMessage == nil)
    }

    @Test("第一次就失败：写下服务器的原话，没有旧内容；点重试先回到「正在加载」，读到后清掉失败")
    func firstFailureThenRetry() async {
        let api = scripted(.failure(ApiError(status: 502, message: "连不上 Rewards 服务，请确认容器正在运行")))
        let model = make(api)
        await model.load()
        #expect(model.state.failureMessage == "连不上 Rewards 服务，请确认容器正在运行")

        api.logsResult = .success([sampleLog(7)])
        api.holdLogs.isOn = true
        let retrying = Task { await model.retry() }
        #expect(await eventually { api.holdLogs.count == 1 })
        #expect(model.state.isLoading, "点重试之后先写「正在加载」")
        #expect(model.isLoading)
        api.holdLogs.release()
        await retrying.value
        #expect(model.state.value?.map(\.id) == [7])
        #expect(!model.isLoading)
    }

    @Test("已经有日志时刷新失败：旧的留着，记下「暂时刷新不了」；下一次读到就清掉")
    func refreshFailureKeepsTheLines() async {
        let api = scripted(.success([sampleLog(1), sampleLog(2)]))
        let model = make(api)
        await model.load()

        api.logsResult = .failure(networkDown)
        await model.load()
        #expect(model.state.value?.map(\.id) == [2, 1])
        #expect(model.refreshFailed)

        api.logsResult = .success([sampleLog(1), sampleLog(2), sampleLog(3)])
        await model.load()
        #expect(model.state.value?.map(\.id) == [3, 2, 1])
        #expect(!model.refreshFailed)
    }

    @Test("同一刻只发一个请求：读的时候再点刷新或下拉都不再发")
    func onlyOneRequestAtATime() async {
        let api = scripted(.success([sampleLog(1)]))
        api.holdLogs.isOn = true
        let model = make(api)
        let first = Task { await model.load() }
        #expect(await eventually { api.holdLogs.count == 1 })

        await model.load()
        await model.load()
        #expect(api.logsCalls == 1)
        #expect(model.isLoading)

        api.holdLogs.release()
        await first.value
        #expect(!model.isLoading)
        #expect(model.state.value?.map(\.id) == [1])
    }

    @Test("读完之后可以再读：刷新会重新发请求")
    func canLoadAgainAfterwards() async {
        let api = scripted(.success([sampleLog(1)]))
        let model = make(api)
        await model.load()
        await model.load()
        #expect(api.logsCalls == 2)
    }

    @Test("start 只读一次：页面再出现（比如侧滑返回又取消）不重复发请求")
    func startReadsOnlyOnce() async {
        let api = scripted(.success([sampleLog(1)]))
        let model = make(api)
        await model.start()
        await model.start()
        #expect(api.logsCalls == 1)
        #expect(model.state.value?.count == 1)
    }

    @Test("请求被取消（离开页面）不算失败，也不卡在读取中")
    func cancellationIsNotAFailure() async {
        let api = scripted(.success([sampleLog(1)]))
        api.logsThrowsCancellation = true
        let model = make(api)
        await model.load()
        #expect(model.state.failureMessage == nil)
        #expect(!model.isLoading)
        #expect(!model.refreshFailed)

        api.logsThrowsCancellation = false
        await model.load()
        #expect(model.state.value?.map(\.id) == [1], "取消之后还能再读")
    }

    @Test("取消发生在已有日志之后：旧内容不变，也不记成刷新失败")
    func cancellationKeepsTheLinesQuietly() async {
        let api = scripted(.success([sampleLog(1)]))
        let model = make(api)
        await model.load()
        api.logsThrowsCancellation = true
        await model.load()
        #expect(model.state.value?.map(\.id) == [1])
        #expect(!model.refreshFailed)
    }
}
