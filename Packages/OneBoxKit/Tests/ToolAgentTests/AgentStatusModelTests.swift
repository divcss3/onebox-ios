import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// Codex 服务状态的读取对齐 Web 的 `AgentView.vue`：连着时 15 秒一次、没连上时 5 秒一次；读不到就沿用上一次的；
/// 横幅只在明确知道「没连上」时出现，一次网络抖动不该吓人。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentStatusModelTests {
    private func make(_ api: ScriptedAgentAPI, clock: ManualClock = ManualClock()) -> AgentStatusModel {
        AgentStatusModel(api: api, clock: clock)
    }

    @Test("读到之前什么都没有：没有状态、不算没连上、没有横幅，也没有发过请求")
    func nothingBeforeTheFirstRead() {
        let api = ScriptedAgentAPI()
        let model = make(api)
        #expect(model.status == nil)
        #expect(!model.isDown)
        #expect(model.banner == nil)
        #expect(api.statusCalls == 0)
    }

    @Test("读到了：状态就在手里，连着时没有横幅")
    func loads() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.load()
        #expect(model.status == makeStatus())
        #expect(!model.isDown)
        #expect(model.banner == nil)
        #expect(api.statusCalls == 1)
    }

    @Test("没连上：横幅出现；没装是另一句话")
    func downShowsABanner() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(connected: false)) }
        let model = make(api)
        await model.load()
        #expect(model.isDown)
        #expect(model.banner?.heading == "没连上 Codex 服务")

        api.statusAnswer = { .success(makeStatus(connected: false, installed: false)) }
        await model.load()
        #expect(model.banner?.heading == "服务器上还没装 Codex 服务")

        api.statusAnswer = { .success(makeStatus()) }
        await model.load()
        #expect(!model.isDown)
        #expect(model.banner == nil)
    }

    @Test("第一次就读不到：不吓人，没有横幅，也没有错误；状态仍是空的")
    func aFirstFailureIsQuiet() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .failure(makeApiError(0, "没有连上服务器")) }
        let model = make(api)
        await model.load()
        #expect(model.status == nil)
        #expect(!model.isDown)
        #expect(model.banner == nil)
    }

    @Test("读到过之后读不到：沿用上一次的，没连上的横幅也照旧")
    func aLaterFailureKeepsTheLastReading() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(connected: false)) }
        let model = make(api)
        await model.load()

        api.statusAnswer = { .failure(makeApiError(500, "服务暂时不可用")) }
        await model.load()
        #expect(model.status == makeStatus(connected: false))
        #expect(model.banner != nil)
    }

    @Test("取消（离开页面）不是失败：状态原样")
    func cancellationChangesNothing() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.load()
        api.throwsCancellation = true
        api.statusAnswer = { .success(makeStatus(connected: false)) }
        await model.load()
        #expect(model.status == makeStatus())
    }

    @Test("迟到的旧答案不会盖掉新的：先发的读取慢，后发的先回来，最后以后发的为准")
    func aLateOldAnswerIsDropped() async {
        let api = ScriptedAgentAPI()
        api.firstStatusHold.isOn = true
        var answers = [makeStatus(connected: false), makeStatus()]
        api.statusAnswer = { .success(answers.removeFirst()) }
        let model = make(api)

        let slow = Task { await model.load() }
        #expect(await eventually { api.firstStatusHold.count == 1 })
        await model.load()
        #expect(model.status == makeStatus())

        api.firstStatusHold.release()
        await slow.value
        #expect(model.status == makeStatus())
        #expect(!model.isDown)
    }

    // MARK: 轮询

    @Test("连着时 15 秒读一次：开始就读，差一秒不读，到点再读")
    func readsEveryFifteenSeconds() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(14))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.statusCalls == 2 })
        model.stop()
    }

    @Test("没连上时改成 5 秒一次，好尽快发现它回来；回来之后恢复 15 秒")
    func retriesFasterWhileDown() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(connected: false)) }
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.statusCalls == 1 && model.isDown })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(4))
        #expect(api.statusCalls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.statusCalls == 2 })

        api.statusAnswer = { .success(makeStatus()) }
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))
        #expect(await eventually { api.statusCalls == 3 && !model.isDown })
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .seconds(14))
        #expect(api.statusCalls == 3)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.statusCalls == 4 })
        model.stop()
    }

    @Test("两个间隔与 Web 一致：15 秒与 5 秒")
    func theIntervals() {
        #expect(AgentStatusModel.refreshInterval == .seconds(15))
        #expect(AgentStatusModel.retryInterval == .seconds(5))
    }

    @Test("重复调用 start 不会多开一条轮询")
    func startIsIdempotent() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        model.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(15))
        #expect(await eventually { api.statusCalls == 2 })
        model.stop()
    }

    @Test("进后台就歇着，回前台立刻补读一次")
    func pausesInTheBackground() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.statusCalls == 1 })
        #expect(await clock.waitForSleepers(1))

        model.pause()
        await clock.advance(by: .seconds(60))
        #expect(api.statusCalls == 1)
        model.resume()
        #expect(await eventually { api.statusCalls == 2 })
        model.stop()
    }

    @Test("「重新检查」立刻读一次并等它读完；已经有一次在路上就并入它，不多发")
    func refreshJoinsARunInFlight() async {
        let api = ScriptedAgentAPI()
        api.statusHold.isOn = true
        let model = make(api)
        model.start()
        #expect(await eventually { api.statusHold.count == 1 })

        let first = Task { await model.refresh() }
        let second = Task { await model.refresh() }
        await Task.yield()
        #expect(api.statusCalls == 1)

        api.statusHold.release()
        await first.value
        await second.value
        #expect(api.statusCalls == 1)
        #expect(model.status != nil)
        model.stop()
    }

    @Test("还没开始轮询时 refresh 也能读一次")
    func refreshWithoutPolling() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.refresh()
        #expect(api.statusCalls == 1)
        #expect(model.status != nil)
    }
}
