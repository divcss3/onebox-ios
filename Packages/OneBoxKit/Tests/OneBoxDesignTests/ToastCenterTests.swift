import OneBoxTestSupport
import Testing

@testable import OneBoxDesign

/// 行为逐条对应 Web 的 `useToast.ts`：最多三条、同类型同文案去重并重置倒计时、错误停得更久。
@MainActor
struct ToastCenterTests {
    let clock = ManualClock()
    let center: ToastCenter

    init() {
        center = ToastCenter(clock: clock)
    }

    @Test("三种提示各留一条，带着类型与文案，新的在后")
    func keepsKindAndMessage() {
        center.success("已保存")
        center.info("正在同步")
        center.error("保存失败")
        #expect(center.toasts.map(\.kind) == [.success, .info, .error])
        #expect(center.toasts.map(\.message) == ["已保存", "正在同步", "保存失败"])
    }

    @Test("同时最多三条：第四条挤掉最早的，被挤掉的那条的计时器也一并撤掉")
    func capsAtThree() async {
        center.info("一")
        center.info("二")
        center.info("三")
        #expect(await clock.waitForSleepers(3))
        center.info("四")
        #expect(center.toasts.map(\.message) == ["二", "三", "四"])
        #expect(await eventually { clock.sleeperCount == 3 })
    }

    @Test("同类型同文案去重：只留一条，返回原来的编号")
    func dedupesSameKindAndMessage() {
        let first = center.error("网络连接失败，请检查网络后重试")
        let again = center.error("网络连接失败，请检查网络后重试")
        #expect(first == again)
        #expect(center.toasts.count == 1)
    }

    @Test("文案相同但类型不同不算重复")
    func differentKindIsNotDuplicate() {
        center.info("好了")
        center.success("好了")
        #expect(center.toasts.count == 2)
    }

    @Test("编号只增不复用，消失之后新来的也是新编号")
    func idsNeverRepeat() {
        let first = center.info("甲")
        center.dismiss(first)
        let second = center.info("甲")
        #expect(second != first)
    }

    @Test("成功与普通提示停 4 秒，错误停 6 秒")
    func durations() async {
        center.success("已保存")
        center.error("保存失败")
        #expect(await clock.waitForSleepers(2))

        await clock.advance(by: .milliseconds(3_999))
        #expect(center.toasts.count == 2)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { center.toasts.map(\.kind) == [.error] })

        await clock.advance(by: .milliseconds(1_999))
        #expect(center.toasts.count == 1)

        await clock.advance(by: .milliseconds(1))
        #expect(await eventually { center.toasts.isEmpty })
    }

    @Test("重复的提示重置倒计时：旧的期限作废，从这一刻重新数")
    func repeatedToastRestartsTimer() async {
        center.error("保存失败")
        #expect(await clock.waitForSleepers(1))
        await clock.advance(by: .seconds(5))

        center.error("保存失败")
        // 旧的计时器被取消、新的挂上：始终只有一个人在睡。
        #expect(await eventually { clock.sleeperCount == 1 && clock.startedSleeps == 2 })

        await clock.advance(by: .seconds(5))
        #expect(center.toasts.count == 1, "从第一次算已经过了 10 秒，但倒计时是从重复的那一刻重新数的")

        await clock.advance(by: .seconds(1))
        #expect(await eventually { center.toasts.isEmpty })
    }

    @Test("睡醒与被顶替前后脚：旧计时器醒来发现自己已被撤销，不能消掉重新挂上的那条")
    func staleTimerDoesNotDismissRearmedToast() async {
        let race = RaceClock()
        let racing = ToastCenter(clock: race)
        racing.error("保存失败")
        #expect(await eventually { race.parkedCount == 1 })

        race.wakeFirst()
        racing.error("保存失败")
        #expect(await eventually { race.parkedCount == 1 })
        for _ in 0..<10 { await Task.yield() }
        #expect(racing.toasts.count == 1)
    }

    @Test("dismiss 立即让它消失并撤掉计时器，别的提示不受影响")
    func dismissRemovesOne() async {
        let first = center.info("一")
        center.info("二")
        #expect(await clock.waitForSleepers(2))
        center.dismiss(first)
        #expect(center.toasts.map(\.message) == ["二"])
        #expect(await eventually { clock.sleeperCount == 1 })
    }

    @Test("dismiss 一个不存在的编号什么也不做")
    func dismissUnknownIsHarmless() {
        center.info("一")
        center.dismiss(999)
        #expect(center.toasts.count == 1)
    }

    @Test("clear 清空全部并撤掉所有计时器")
    func clearRemovesAll() async {
        center.info("一")
        center.error("二")
        #expect(await clock.waitForSleepers(2))
        center.clear()
        #expect(center.toasts.isEmpty)
        #expect(await eventually { clock.sleeperCount == 0 })
    }
}
