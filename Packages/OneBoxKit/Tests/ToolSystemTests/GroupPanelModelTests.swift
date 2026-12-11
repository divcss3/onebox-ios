import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 服务商的余额与「发送测试」，逐条对应 Web 的 `GroupBalance.test.ts` 与 `GroupTest.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct GroupPanelModelTests {
    private func balanceModel(_ api: ScriptedSystemAPI, id: String = "deepseek", title: String = "DeepSeek")
        -> BalanceModel
    {
        BalanceModel(groupID: id, title: title, api: api)
    }

    // MARK: 余额

    @Test("向服务器问自己这一组的余额，答案就是一对对「名称 数值」")
    func asksAboutItsOwnGroup() async {
        let api = ScriptedSystemAPI(balance: [.value(deepseekBalance)])
        let model = balanceModel(api, id: "openrouter", title: "OpenRouter")

        await model.load()

        #expect(api.balanceCalls == ["openrouter"])
        #expect(model.view == deepseekBalance)
        #expect(model.view?.items.map(\.value) == ["¥12.34", "¥10.00", "¥2.34"])
        #expect(model.failure == nil)
        #expect(!model.isLoading)
    }

    @Test("答案回来之前：在查，还没有数字")
    func isLookingUntilTheServerAnswers() async {
        let api = ScriptedSystemAPI(balance: [.hold])
        let model = balanceModel(api)
        let loading = Task { await model.load() }
        #expect(await eventually { api.balanceScript.heldCount == 1 })

        #expect(model.isLoading)
        #expect(model.view == nil)
        #expect(model.failure == nil)

        api.balanceScript.release(with: .success(deepseekBalance))
        await loading.value
        #expect(!model.isLoading)
    }

    @Test("有的账户给不全数字：数字旁边带着服务器的说明")
    func noteComesWithTheNumbers() async {
        let note = "OpenRouter 只能查到这把 Key 的额度，账户里充了多少钱要到网站上看。"
        let api = ScriptedSystemAPI(balance: [.value(balance(["$3.20"], message: note))])
        let model = balanceModel(api)

        await model.load()

        #expect(model.view?.items.map(\.value) == ["$3.20"])
        #expect(model.view?.message == note)
        #expect(model.view?.state == .ok)
    }

    @Test("还没填 Key：只说明下一步，没有数字，也不是故障")
    func noKeyIsAnInstructionNotAnAlarm() async {
        let api = ScriptedSystemAPI(
            balance: [
                .value(balance([], state: .noKey, message: "「系统管理」里还没有设置 DeepSeek 的 API Key"))
            ])
        let model = balanceModel(api)

        await model.load()

        #expect(model.view?.state == .noKey)
        #expect(model.view?.items.isEmpty == true)
        #expect(model.view?.message == "「系统管理」里还没有设置 DeepSeek 的 API Key")
        #expect(model.failure == nil)
    }

    @Test("服务商那头失败：原因在回答里，是红字")
    func providerFailureIsInTheAnswer() async {
        let api = ScriptedSystemAPI(
            balance: [.value(balance([], state: .failed, message: "DeepSeek 不认这个 API Key（HTTP 401），请到「系统管理」检查"))])
        let model = balanceModel(api)

        await model.load()

        #expect(model.view?.state == .failed)
        #expect(model.view?.message == "DeepSeek 不认这个 API Key（HTTP 401），请到「系统管理」检查")
        #expect(model.view?.items.isEmpty == true)
    }

    @Test("我们自己的服务器答不上来：原因是失败，旧数字也不留")
    func ourOwnServerNotAnsweringClearsTheOldNumbers() async {
        let api = ScriptedSystemAPI(balance: [.value(deepseekBalance), .failure(networkDown)])
        let model = balanceModel(api)
        await model.load()
        #expect(model.view != nil)

        await model.load()

        #expect(model.view == nil, "摆着上一次的余额，比什么都不摆更容易让人误会")
        #expect(model.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("再查一次：新数字换掉旧的，失败的标记也没了")
    func looksAgainOnRequest() async {
        let api = ScriptedSystemAPI(
            balance: [.failure(networkDown), .value(balance(["¥11.00"]))])
        let model = balanceModel(api)
        await model.load()
        #expect(model.failure != nil)

        await model.refresh()

        #expect(api.balanceCalls.count == 2)
        #expect(model.view?.items.map(\.value) == ["¥11.00"])
        #expect(model.failure == nil)
    }

    @Test("重新查的时候旧数字还留在屏幕上，并且说在忙")
    func keepsTheOldNumbersWhileItLooksAgain() async {
        let api = ScriptedSystemAPI(balance: [.value(deepseekBalance), .hold])
        let model = balanceModel(api)
        await model.load()

        let again = Task { await model.refresh() }
        #expect(await eventually { api.balanceScript.heldCount == 1 })

        #expect(model.view == deepseekBalance)
        #expect(model.isLoading)
        api.balanceScript.release(with: .success(deepseekBalance))
        await again.value
    }

    @Test("上一次还在路上，用户点刷新不会叠第二次")
    func doesNotStackASecondLookOnTopOfOneUnderWay() async {
        let api = ScriptedSystemAPI(balance: [.hold])
        let model = balanceModel(api)
        let first = Task { await model.load() }
        #expect(await eventually { api.balanceScript.heldCount == 1 })

        await model.refresh()

        #expect(api.balanceCalls.count == 1)
        api.balanceScript.release(with: .success(deepseekBalance))
        await first.value
    }

    @Test("换了 Key 就重查，给旧 Key 的答案晚到了也不会落地")
    func lateAnswerForTheOldKeyNeverLands() async {
        let api = ScriptedSystemAPI(balance: [.hold, .value(balance(["¥99.00"]))])
        let model = balanceModel(api)
        let old = Task { await model.load() }
        #expect(await eventually { api.balanceScript.heldCount == 1 })

        await model.load()
        api.balanceScript.release(with: .success(balance(["¥1.00"])))
        await old.value

        #expect(api.balanceCalls.count == 2)
        #expect(model.view?.items.map(\.value) == ["¥99.00"])
        #expect(!model.isLoading)
    }

    @Test("给旧 Key 的失败晚到了，同样盖不掉新的数字")
    func lateFailureForTheOldKeyNeverLandsEither() async {
        let api = ScriptedSystemAPI(balance: [.hold, .value(balance(["¥99.00"]))])
        let model = balanceModel(api)
        let old = Task { await model.load() }
        #expect(await eventually { api.balanceScript.heldCount == 1 })

        await model.load()
        api.balanceScript.release(with: .failure(networkDown))
        await old.value

        #expect(model.view?.items.map(\.value) == ["¥99.00"])
        #expect(model.failure == nil)
    }

    @Test("取消不算失败：旧数字原样留着")
    func cancellationKeepsWhatItHas() async {
        let api = ScriptedSystemAPI(balance: [.value(deepseekBalance), .failure(CancellationError())])
        let model = balanceModel(api)
        await model.load()

        await model.load()

        #expect(model.view == deepseekBalance)
        #expect(model.failure == nil)
        #expect(!model.isLoading)
    }

    // MARK: 发送测试

    private func testModel(_ api: ScriptedSystemAPI, id: String = "bark") -> GroupTestModel {
        GroupTestModel(groupID: id, api: api)
    }

    @Test("按下之前什么也不发；按下后问服务器自己这一组，结果原样摆出来")
    func sendsNothingUntilAsked() async {
        let api = ScriptedSystemAPI()
        let model = testModel(api)
        #expect(api.testCalls.isEmpty)
        #expect(model.view == nil)

        await model.send()

        #expect(api.testCalls == ["bark"])
        #expect(model.view?.state == .ok)
        #expect(model.view?.message == "已发送，请看看手机上收到了没有。")
        #expect(model.failure == nil)
    }

    @Test("还没配置：告诉先去填什么，不是故障")
    func tellsWhatToFillInFirst() async {
        let api = ScriptedSystemAPI(
            test: [
                .value(
                    TestPayload(state: .noKey, message: "「系统管理」里还没有设置 Bark 的设备密钥", checkedAt: checkedAt))
            ])
        let model = testModel(api)

        await model.send()

        #expect(model.view?.state == .noKey)
        #expect(model.view?.message == "「系统管理」里还没有设置 Bark 的设备密钥")
        #expect(model.failure == nil)
    }

    @Test("没发成：原因在结果里，是红字")
    func couldNotBeSent() async {
        let api = ScriptedSystemAPI(
            test: [.value(TestPayload(state: .failed, message: "Bark 服务器没有回应", checkedAt: checkedAt))])
        let model = testModel(api)

        await model.send()

        #expect(model.view?.state == .failed)
        #expect(model.view?.message == "Bark 服务器没有回应")
    }

    @Test("我们自己的服务器答不上来：写原因，也不留上一次的「已发送」")
    func ourOwnServerNotAnsweringForgetsTheLastResult() async {
        let api = ScriptedSystemAPI(
            test: [
                .value(TestPayload(state: .ok, message: "已发送，请看看手机上收到了没有。", checkedAt: checkedAt)),
                .failure(networkDown),
            ])
        let model = testModel(api)
        await model.send()
        #expect(model.view != nil)

        await model.send()

        #expect(model.view == nil)
        #expect(model.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("上一条还在路上，不会再发第二条")
    func doesNotSendASecondMessageWhileTheFirstIsOnItsWay() async {
        let api = ScriptedSystemAPI(test: [.hold])
        let model = testModel(api)
        let first = Task { await model.send() }
        #expect(await eventually { api.testScript.heldCount == 1 })
        #expect(model.isSending)

        await model.send()

        #expect(api.testCalls.count == 1)
        api.testScript.release(with: .success(TestPayload(state: .ok, message: "已发送", checkedAt: checkedAt)))
        await first.value
        #expect(!model.isSending)
    }
}
