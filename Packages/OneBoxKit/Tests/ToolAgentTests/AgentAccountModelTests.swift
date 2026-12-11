import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 账户读数对齐 Web 的 `AgentView.vue`：余额与剩余次数各 60 秒读一次；余额是 DeepSeek 账户的，确知当前对话是 OpenRouter 的才不读；
/// 剩余次数是 OpenRouter 的，确知是 DeepSeek 的才不读；还不知道是谁的时两样都读；读不到就沿用上一次的、不提醒。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentAccountModelTests {
    private func make(_ api: ScriptedAgentAPI, clock: ManualClock = ManualClock()) -> AgentAccountModel {
        AgentAccountModel(api: api, clock: clock)
    }

    @Test("读到之前什么都没有，也没有发过请求；间隔是 60 秒")
    func nothingBeforeTheFirstRead() {
        let api = ScriptedAgentAPI()
        let model = make(api)
        #expect(model.balance == nil)
        #expect(model.quota == nil)
        #expect(api.balanceCalls == 0)
        #expect(api.quotaCalls == 0)
        #expect(AgentAccountModel.interval == .seconds(60))
    }

    @Test("还不知道当前对话用哪家：开始时两样都读")
    func readsBothWhenUnknown() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        model.start()
        #expect(await eventually { model.balance == makeBalance() && model.quota == makeQuota() })
        #expect(api.balanceCalls == 1)
        #expect(api.quotaCalls == 1)
        model.stop()
    }

    @Test("确知是 OpenRouter 的对话：不读余额，只读剩余次数")
    func openRouterReadsOnlyTheQuota() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        model.follow(provider: .openrouter)
        model.start()
        #expect(await eventually { model.quota != nil })
        #expect(api.balanceCalls == 0)
        #expect(model.balance == nil)
        model.stop()
    }

    @Test("确知是 DeepSeek 的对话：不读剩余次数，只读余额")
    func deepSeekReadsOnlyTheBalance() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        model.follow(provider: .deepseek)
        model.start()
        #expect(await eventually { model.balance != nil })
        #expect(api.quotaCalls == 0)
        #expect(model.quota == nil)
        model.stop()
    }

    @Test("从 OpenRouter 换到 DeepSeek：余额立刻读一次，不用等一轮；剩余次数不再读")
    func switchingProviderReadsTheNewFigureAtOnce() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.follow(provider: .openrouter)
        model.start()
        #expect(await eventually { api.quotaCalls == 1 })
        #expect(await clock.waitForSleepers(1))
        #expect(api.balanceCalls == 0)

        model.follow(provider: .deepseek)
        #expect(await eventually { api.balanceCalls == 1 })
        #expect(await eventually { model.balance != nil })

        // 剩余次数的轮询歇了：再久也不读。
        await clock.advance(by: .seconds(600))
        #expect(await eventually { api.balanceCalls >= 2 })
        #expect(api.quotaCalls == 1)
        model.stop()
    }

    @Test("每 60 秒读一次：差一秒不读，到点再读")
    func readsEverySixtySeconds() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.balanceCalls == 1 && api.quotaCalls == 1 })
        #expect(await clock.waitForSleepers(2))

        await clock.advance(by: .seconds(59))
        #expect(api.balanceCalls == 1)
        #expect(api.quotaCalls == 1)
        await clock.advance(by: .seconds(1))
        #expect(await eventually { api.balanceCalls == 2 && api.quotaCalls == 2 })
        model.stop()
    }

    @Test("读到过之后读不到：沿用上一次的，不提醒")
    func aFailureKeepsTheLastReading() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.loadBalance()
        await model.loadQuota()

        api.balanceAnswer = { .failure(makeApiError(500, "读取失败")) }
        api.quotaAnswer = { .failure(makeApiError(500, "读取失败")) }
        await model.loadBalance()
        await model.loadQuota()
        #expect(model.balance == makeBalance())
        #expect(model.quota == makeQuota())
    }

    @Test("第一次就读不到：是空的，不是错误")
    func aFirstFailureIsQuiet() async {
        let api = ScriptedAgentAPI()
        api.balanceAnswer = { .failure(makeApiError(0, "没有连上服务器")) }
        let model = make(api)
        await model.loadBalance()
        #expect(model.balance == nil)
    }

    @Test("服务器说查不到（200 加 failed）不是接口失败：读数照样存下，由界面写原因")
    func aReadingThatSaysFailedIsStillAReading() async {
        let api = ScriptedAgentAPI()
        let failed = makeBalance(state: .failed, available: false, total: "", message: "读取 DeepSeek 余额失败")
        api.balanceAnswer = { .success(failed) }
        let model = make(api)
        await model.loadBalance()
        #expect(model.balance == failed)
    }

    @Test("取消（离开页面）不是失败：读数原样")
    func cancellationChangesNothing() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        await model.loadBalance()
        api.throwsCancellation = true
        api.balanceAnswer = { .success(makeBalance(total: "1.00")) }
        await model.loadBalance()
        #expect(model.balance == makeBalance())
    }

    @Test("迟到的旧余额不会盖掉新的：先发的读取慢，后发的先回来")
    func aLateOldBalanceIsDropped() async {
        let api = ScriptedAgentAPI()
        api.firstBalanceHold.isOn = true
        var answers = [makeBalance(total: "1.00"), makeBalance(total: "2.00")]
        api.balanceAnswer = { .success(answers.removeFirst()) }
        let model = make(api)

        let slow = Task { await model.loadBalance() }
        #expect(await eventually { api.firstBalanceHold.count == 1 })
        await model.loadBalance()
        #expect(model.balance?.total == "2.00")

        api.firstBalanceHold.release()
        await slow.value
        #expect(model.balance?.total == "2.00")
    }

    @Test("迟到的旧剩余次数同样不会盖掉新的")
    func aLateOldQuotaIsDropped() async {
        let api = ScriptedAgentAPI()
        api.firstQuotaHold.isOn = true
        var answers = [makeQuota(remaining: 10), makeQuota(remaining: 9)]
        api.quotaAnswer = { .success(answers.removeFirst()) }
        let model = make(api)

        let slow = Task { await model.loadQuota() }
        #expect(await eventually { api.firstQuotaHold.count == 1 })
        await model.loadQuota()
        #expect(model.quota?.remaining == 9)

        api.firstQuotaHold.release()
        await slow.value
        #expect(model.quota?.remaining == 9)
    }

    @Test("回复结束时 refresh 把两份读数各读一次并等读完；不相干的那份不读")
    func refreshReadsWhatIsRelevant() async {
        let api = ScriptedAgentAPI()
        let model = make(api)
        model.follow(provider: .openrouter)
        await model.refresh()
        #expect(api.quotaCalls == 1)
        #expect(api.balanceCalls == 0)

        model.follow(provider: nil)
        await model.refresh()
        #expect(api.quotaCalls == 2)
        #expect(api.balanceCalls == 1)
    }

    @Test("进后台就歇着，回前台立刻补读")
    func pausesInTheBackground() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await eventually { api.balanceCalls == 1 && api.quotaCalls == 1 })
        #expect(await clock.waitForSleepers(2))

        model.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.balanceCalls == 1)
        #expect(api.quotaCalls == 1)
        model.resume()
        #expect(await eventually { api.balanceCalls == 2 && api.quotaCalls == 2 })
        model.stop()
    }

    @Test("stop 之后不再有计时器遗留")
    func stopLeavesNoTimers() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let model = make(api, clock: clock)
        model.start()
        #expect(await clock.waitForSleepers(2))
        model.stop()
        #expect(await eventually { clock.sleeperCount == 0 })
    }
}
