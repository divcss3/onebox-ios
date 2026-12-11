import OneBoxTestSupport
import Testing

@testable import OneBoxDesign

/// 状态机对应 Web 下单表单的「点一下挂单、再点一下确认」（`OrderForm.vue`）：
/// 第一次点击只是进入确认态，十秒不确认就当作没点过，确认态里再点一下才真的去做。
@MainActor
struct TwoStepControllerTests {
    let clock = ManualClock()
    let step: TwoStepController

    init() {
        step = TwoStepController(clock: clock)
    }

    @Test("第一次点击进入确认态且不执行，确认态里再点一次才执行并复原")
    func armsThenConfirms() {
        #expect(!step.isArmed)
        #expect(step.tap() == false)
        #expect(step.isArmed)
        #expect(step.tap() == true)
        #expect(!step.isArmed)
    }

    @Test("执行之后再点又是第一次：一次确认只管一次")
    func confirmationIsSingleUse() {
        _ = step.tap()
        _ = step.tap()
        #expect(step.tap() == false)
        #expect(step.isArmed)
    }

    @Test("同一刻连点三下：只有第二下算执行")
    func rapidTapsExecuteOnce() {
        let results = [step.tap(), step.tap(), step.tap()]
        #expect(results == [false, true, false])
    }

    @Test("确认态过十秒自动复原；还差一毫秒时仍在确认态")
    func resetsAfterTenSeconds() async {
        _ = step.tap()
        #expect(await clock.waitForSleepers(1))

        await clock.advance(by: .milliseconds(9_999))
        #expect(step.isArmed)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { !step.isArmed })
    }

    @Test("复原之后再点是新的第一次，要重新确认")
    func tapAfterTimeoutStartsOver() async {
        _ = step.tap()
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(10))
        #expect(await eventually { !step.isArmed })

        #expect(step.tap() == false)
        #expect(step.isArmed)
    }

    @Test("cancel 立刻复原并撤掉计时器")
    func cancelResetsAndStopsTimer() async {
        _ = step.tap()
        #expect(await clock.waitForSleepers(1))
        step.cancel()
        #expect(!step.isArmed)
        #expect(await eventually { clock.sleeperCount == 0 })
    }

    @Test("确认之后计时器也撤掉：不会在之后误把新一轮的确认态提前复原")
    func confirmingStopsTimer() async {
        _ = step.tap()
        #expect(await clock.waitForSleepers(1))
        _ = step.tap()
        #expect(await eventually { clock.sleeperCount == 0 })

        _ = step.tap()
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(9))
        #expect(step.isArmed)
    }

    @Test("睡醒与被撤销前后脚：旧计时器醒来发现自己已被撤销，不能把新一轮的确认态复原")
    func staleTimerDoesNotResetNewArm() async {
        let race = RaceClock()
        let racing = TwoStepController(clock: race)
        _ = racing.tap()
        #expect(await eventually { race.parkedCount == 1 })

        race.wakeFirst()
        _ = racing.tap()
        _ = racing.tap()
        #expect(await eventually { race.parkedCount == 1 })
        for _ in 0..<10 { await Task.yield() }
        #expect(racing.isArmed)
    }

    @Test("没在确认态时 cancel 什么也不做")
    func cancelWhenIdle() {
        step.cancel()
        #expect(!step.isArmed)
    }
}
