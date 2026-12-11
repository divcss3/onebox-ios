import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

@MainActor
struct FormStateTests {
    @Test("成功：返回 true，提交中的标记收回，没有失败")
    func success() async {
        let form = FormState()
        let done = await form.run {}
        #expect(done)
        #expect(!form.isSaving)
        #expect(form.failure == nil)
    }

    @Test("失败：写下服务器的原话，并给界面一个滚到失败处的信号")
    func failure() async {
        let form = FormState()
        let done = await form.run { throw writeFailure }
        #expect(!done)
        #expect(form.failure == "基金服务暂时无法保存")
        #expect(form.attention?.place == .failure)
        #expect(!form.isSaving)
    }

    @Test("不是服务器的错（bug）：用兜底文案，不把内部描述给人看")
    func foreignErrorUsesTheFallback() async {
        struct Boom: Error {}
        let form = FormState()
        _ = await form.run { throw Boom() }
        #expect(form.failure == Messages.fallbackFailure)
    }

    @Test("取消与门禁挡下都不算表单的失败：前者是人走开了，后者由认证流程接手")
    func cancellationAndGateRefusal() async {
        let form = FormState()
        #expect(!(await form.run { throw CancellationError() }))
        #expect(!(await form.run { throw ApiError(status: 401, message: "请先登录") }))
        #expect(form.failure == nil)
        #expect(form.attention == nil)
    }

    @Test("提交途中再提交直接忽略，只发一次")
    func singleFlight() async {
        let form = FormState()
        let hold = Hold()
        hold.isOn = true
        let runs = Counter()
        let first = Task {
            await form.run {
                runs.bump()
                await hold.wait()
            }
        }
        #expect(await eventually { form.isSaving })
        #expect(!(await form.run { runs.bump() }))
        hold.release()
        #expect(await first.value)
        #expect(runs.value == 1)
    }

    @Test("每次指向都是新的信号：同一处连着出错也要再滚一次")
    func beaconsAreFresh() {
        let form = FormState()
        form.point(at: .code)
        let first = form.attention
        form.point(at: .code)
        #expect(form.attention != first)
        #expect(form.attention?.place == .code)
    }

    @Test("再次提交先清掉上一次的失败")
    func resubmitClearsTheFailure() async {
        let form = FormState()
        _ = await form.run { throw writeFailure }
        #expect(form.failure != nil)
        #expect(await form.run {})
        #expect(form.failure == nil)
    }
}

@MainActor
struct AddFundFormModelTests {
    private func make(
        api: ScriptedManageAPI = ScriptedManageAPI(), toasts: ToastCenter = ToastCenter(), saved: Counter = Counter()
    ) -> AddFundFormModel {
        AddFundFormModel(api: api, toasts: toasts, onSaved: { saved.bump() })
    }

    @Test("什么都不填：指出基金代码，不发请求")
    func emptyFormPointsAtTheCode() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let model = make(api: api, toasts: toasts)
        #expect(!(await model.submit()))
        #expect(model.codeError == "基金代码为 6 位数字")
        #expect(model.form.attention?.place == .code)
        #expect(api.calls.isEmpty)
        #expect(toasts.toasts.isEmpty)
    }

    @Test("每一项的错误一次写全，滚到第一处")
    func everyErrorAtOnce() async {
        let model = make()
        model.code = "12"
        model.name = String(repeating: "基", count: 61)
        model.shares = "abc"
        model.holdingReturn = "x"
        model.dcaAmount = "-1"
        #expect(!(await model.submit()))
        #expect(model.codeError == "基金代码为 6 位数字")
        #expect(model.nameError == "名称长度为 1–60 个字符")
        #expect(model.sharesError == "持有份额格式不正确")
        #expect(model.holdingReturnError == "持有收益格式不正确")
        #expect(model.dcaError == "定投金额须在 0 到 100000 之间")
        #expect(model.form.attention?.place == .code)
    }

    @Test("份额与持有收益互相矛盾：错误记在持有收益上，并滚到它")
    func contradictoryPair() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.code = "000001"
        model.holdingReturn = "10"
        #expect(!(await model.submit()))
        #expect(model.holdingReturnError == "份额为空或 0 时，持有收益必须为 0 或留空")
        #expect(model.sharesError == nil)
        #expect(model.form.attention?.place == .holdingReturn)
        #expect(api.calls.isEmpty)
    }

    @Test("合格：送出去的是去了空白的代码与数；成功提示、通知页面、返回 true")
    func sendsTheCleanedValues() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.code = " 000001 "
        model.name = " 示例基金 "
        model.shares = "100"
        model.holdingReturn = "-5.5"
        model.dcaAmount = "50"
        #expect(await model.submit())
        #expect(
            api.calls == [
                .addFund(
                    AddFundInput(
                        code: "000001", name: "示例基金", shares: 100, holdingReturn: -5.5, dcaAmount: 50))
            ])
        #expect(toastTexts(toasts, .success) == ["已添加基金"])
        #expect(saved.value == 1)
        #expect(model.codeError == nil)
    }

    @Test("只填代码：名字、份额、持有收益、定投都不送，由服务器去查")
    func onlyTheCode() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.code = "000001"
        model.name = "   "
        #expect(await model.submit())
        #expect(api.calls == [.addFund(AddFundInput(code: "000001"))])
    }

    @Test("失败：原话写在表单里，填的内容原样留着，不弹提示、不通知页面")
    func failureStaysInTheForm() async {
        let api = ScriptedManageAPI()
        api.writeFailure = writeFailure
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.code = "000001"
        model.name = "示例基金"
        #expect(!(await model.submit()))
        #expect(model.form.failure == "基金服务暂时无法保存")
        #expect(model.code == "000001" && model.name == "示例基金")
        #expect(toasts.toasts.isEmpty)
        #expect(saved.value == 0)
        // 改一改还能再交。
        api.writeFailure = nil
        #expect(await model.submit())
        #expect(model.form.failure == nil)
        #expect(saved.value == 1)
    }

    @Test("提交途中再点提交被忽略：不重新校验，也只发一次")
    func singleFlight() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let model = make(api: api)
        model.code = "000001"
        let first = Task { await model.submit() }
        #expect(await eventually { model.isSaving })
        // 途中把输入改坏：被忽略的那一次不能去重新校验、把错误写到界面上。
        model.code = "bad"
        #expect(!(await model.submit()))
        #expect(model.codeError == nil)
        api.hold.release()
        #expect(await first.value)
        #expect(api.writes.count == 1)
    }
}

@MainActor
struct CalibrateFormModelTests {
    private func make(
        fund: Fund = sampleFund(id: 7, shares: 6400.1234, holdingReturn: 2004.23),
        api: ScriptedManageAPI = ScriptedManageAPI(),
        toasts: ToastCenter = ToastCenter(), saved: Counter = Counter()
    ) -> CalibrateFormModel {
        CalibrateFormModel(fund: fund, api: api, toasts: toasts, onSaved: { saved.bump() })
    }

    @Test("输入框一开始是现在的值，整数不带小数点")
    func prefilled() {
        let model = make()
        #expect(model.shares == "6400.1234")
        #expect(model.holdingReturn == "2004.23")
        let whole = make(fund: sampleFund(shares: 100, holdingReturn: -10))
        #expect(whole.shares == "100" && whole.holdingReturn == "-10")
    }

    @Test("份额有错滚到份额，持有收益有错滚到持有收益；都不发请求")
    func errorsPointAtTheField() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.shares = ""
        #expect(!(await model.submit()))
        #expect(model.sharesError == "请填写持有份额")
        #expect(model.form.attention?.place == .shares)
        model.shares = "100"
        model.holdingReturn = "abc"
        #expect(!(await model.submit()))
        #expect(model.sharesError == nil)
        #expect(model.holdingError == "持有收益格式不正确")
        #expect(model.form.attention?.place == .holdingReturn)
        #expect(api.calls.isEmpty)
    }

    @Test("合格：按这只基金的编号校准，成功提示并通知页面")
    func saves() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.shares = "120.5"
        model.holdingReturn = "-30"
        #expect(await model.submit())
        #expect(api.calls == [.calibrate(7, CalibrateInput(shares: 120.5, holdingReturn: -30))])
        #expect(toastTexts(toasts, .success) == ["已校准持仓"])
        #expect(saved.value == 1)
    }

    @Test("提交途中再点提交被忽略：不重新校验，也只发一次")
    func singleFlight() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let model = make(api: api)
        let first = Task { await model.submit() }
        #expect(await eventually { model.isSaving })
        model.shares = ""
        #expect(!(await model.submit()))
        #expect(model.sharesError == nil)
        api.hold.release()
        #expect(await first.value)
        #expect(api.writes.count == 1)
    }

    @Test("失败写在表单里，不通知页面")
    func failure() async {
        let api = ScriptedManageAPI()
        api.writeFailure = ApiError(status: 409, message: "还没有这只基金的净值，稍后再试")
        let saved = Counter()
        let model = make(api: api, saved: saved)
        #expect(!(await model.submit()))
        #expect(model.form.failure == "还没有这只基金的净值，稍后再试")
        #expect(saved.value == 0)
    }
}

@MainActor
struct DcaFormModelTests {
    private func make(
        fund: Fund = sampleFund(id: 3, dcaAmount: 100), api: ScriptedManageAPI = ScriptedManageAPI(),
        toasts: ToastCenter = ToastCenter(), saved: Counter = Counter()
    ) -> DcaFormModel {
        DcaFormModel(fund: fund, api: api, toasts: toasts, onSaved: { saved.bump() })
    }

    @Test("输入框一开始是现在的定投金额；没开定投是 0")
    func prefilled() {
        #expect(make().amount == "100")
        #expect(make(fund: sampleFund(dcaAmount: 0)).amount == "0")
        #expect(make(fund: sampleFund(dcaAmount: 12.5)).amount == "12.5")
    }

    @Test("改成别的金额：「定投已更新」，只送定投金额，不送名字")
    func updates() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let model = make(api: api, toasts: toasts)
        model.amount = "80.5"
        #expect(await model.submit())
        #expect(api.calls == [.updateFund(3, UpdateFundInput(name: nil, dcaAmount: 80.5))])
        #expect(toastTexts(toasts, .success) == ["定投已更新"])
    }

    @Test("改成 0 是关闭定投，提示不同")
    func zeroTurnsItOff() async {
        let toasts = ToastCenter()
        let model = make(toasts: toasts)
        model.amount = "0"
        #expect(await model.submit())
        #expect(toastTexts(toasts, .success) == ["已关闭定投"])
    }

    @Test("提交途中再点提交被忽略：不重新校验，也只发一次")
    func singleFlight() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let model = make(api: api)
        model.amount = "80"
        let first = Task { await model.submit() }
        #expect(await eventually { model.isSaving })
        model.amount = "abc"
        #expect(!(await model.submit()))
        #expect(model.amountError == nil)
        api.hold.release()
        #expect(await first.value)
        #expect(api.writes.count == 1)
    }

    @Test("留空、三位小数、超范围都拦下，错误写在输入框上")
    func errors() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        for (input, message) in [
            ("", "请填写定投金额"), ("1.234", "定投金额最多两位小数"), ("100001", "定投金额须在 0 到 100000 之间"),
        ] {
            model.amount = input
            #expect(!(await model.submit()))
            #expect(model.amountError == message)
            #expect(model.form.attention?.place == .dca)
        }
        #expect(api.calls.isEmpty)
    }
}

@MainActor
struct RenameFormModelTests {
    private func make(
        fund: Fund = sampleFund(id: 5, name: "示例基金"), api: ScriptedManageAPI = ScriptedManageAPI(),
        toasts: ToastCenter = ToastCenter(), saved: Counter = Counter()
    ) -> RenameFormModel {
        RenameFormModel(fund: fund, api: api, toasts: toasts, onSaved: { saved.bump() })
    }

    @Test("输入框一开始是现在的名字")
    func prefilled() {
        #expect(make().name == "示例基金")
    }

    @Test("名字不能空、不能超过 60 个字符")
    func errors() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.name = "   "
        #expect(!(await model.submit()))
        #expect(model.nameError == "名称长度为 1–60 个字符")
        #expect(model.form.attention?.place == .name)
        model.name = String(repeating: "基", count: 61)
        #expect(!(await model.submit()))
        #expect(api.calls.isEmpty)
    }

    @Test("合格：送去了空白的新名字，「已改名」")
    func saves() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.name = "  新名字  "
        #expect(await model.submit())
        #expect(api.calls == [.updateFund(5, UpdateFundInput(name: "新名字", dcaAmount: nil))])
        #expect(toastTexts(toasts, .success) == ["已改名"])
        #expect(saved.value == 1)
    }

    @Test("提交途中再点提交被忽略：不重新校验，也只发一次")
    func singleFlight() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let model = make(api: api)
        model.name = "新名字"
        let first = Task { await model.submit() }
        #expect(await eventually { model.isSaving })
        model.name = ""
        #expect(!(await model.submit()))
        #expect(model.nameError == nil)
        api.hold.release()
        #expect(await first.value)
        #expect(api.writes.count == 1)
    }
}
