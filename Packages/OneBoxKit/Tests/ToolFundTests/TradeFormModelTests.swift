import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

@MainActor
struct TradeFormModelTests {
    private func make(
        api: ScriptedManageAPI = ScriptedManageAPI(), toasts: ToastCenter = ToastCenter(), saved: Counter = Counter(),
        today: String = "2026-12-08"
    ) -> TradeFormModel {
        TradeFormModel(fund: sampleFund(id: 4), today: today, api: api, toasts: toasts, onSaved: { saved.bump() })
    }

    @Test("一开始是买入，什么都没填")
    func startsAsBuy() {
        let model = make()
        #expect(model.side == .buy)
        #expect(model.amount.isEmpty && model.sellShares.isEmpty && model.date.isEmpty)
        #expect(!model.sellAll)
        #expect(TradeSide.allCases.map(\.title) == ["买入", "卖出"])
    }

    // MARK: 买入

    @Test("买入：金额合格、日期留空——送金额，不送日期；待确认的提示带上「待净值公布后确认」")
    func buyPending() async {
        let api = ScriptedManageAPI()
        api.tradeResult = sampleTradeResult(status: "pending", date: "2026-12-09")
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.amount = "100"
        #expect(await model.submit())
        #expect(api.calls == [.recordTrade(4, RecordTradeInput(kind: "buy", amount: 100))])
        #expect(toastTexts(toasts, .success) == ["已记买入，交易日 2026-12-09，待净值公布后确认"])
        #expect(saved.value == 1)
    }

    @Test("买入：已确认的不再说待确认；填了日期就送日期")
    func buyConfirmed() async {
        let api = ScriptedManageAPI()
        api.tradeResult = sampleTradeResult(status: "confirmed", date: "2026-12-05")
        let toasts = ToastCenter()
        let model = make(api: api, toasts: toasts)
        model.amount = "100.5"
        model.date = " 2026-12-05 "
        #expect(await model.submit())
        #expect(api.calls == [.recordTrade(4, RecordTradeInput(kind: "buy", amount: 100.5, date: "2026-12-05"))])
        #expect(toastTexts(toasts, .success) == ["已记买入，交易日 2026-12-05"])
    }

    @Test("买入：金额与日期的错误一次写全，先滚到金额")
    func buyErrors() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.amount = "0"
        model.date = "2026-12-09"
        #expect(!(await model.submit()))
        #expect(model.amountError == "买入金额须大于 0 且不超过 1 亿元")
        #expect(model.dateError == "不能记到将来")
        #expect(model.form.attention?.place == .amount)
        #expect(api.calls.isEmpty)
    }

    @Test("只有日期错：滚到日期；日期不能晚于服务器给的今天，不是手机的")
    func dateOnlyError() async {
        let model = make(today: "2026-12-08")
        model.amount = "100"
        model.date = "2026-12-09"
        #expect(!(await model.submit()))
        #expect(model.amountError == nil)
        #expect(model.form.attention?.place == .date)
        model.date = "2026-12-08"
        #expect(await model.submit())
    }

    // MARK: 卖出

    @Test("卖出：送份额，不送金额也不送「全部」")
    func sellShares() async {
        let api = ScriptedManageAPI()
        api.tradeResult = sampleTradeResult(status: "confirmed", date: "2026-12-07")
        let toasts = ToastCenter()
        let model = make(api: api, toasts: toasts)
        model.side = .sell
        model.sellShares = "12.5"
        model.date = "2026-12-05"
        #expect(await model.submit())
        #expect(api.calls == [.recordTrade(4, RecordTradeInput(kind: "sell", shares: 12.5, date: "2026-12-05"))])
        #expect(toastTexts(toasts, .success) == ["已记卖出，交易日 2026-12-07"])
    }

    @Test("卖出份额不合格：写在份额上，滚到份额")
    func sellSharesError() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.side = .sell
        model.sellShares = "0"
        #expect(!(await model.submit()))
        #expect(model.sharesError == "卖出份额须大于 0 且不超过 10 亿份")
        #expect(model.form.attention?.place == .shares)
        #expect(api.calls.isEmpty)
    }

    @Test("全部卖出：不看份额框（空着也行），只送 all")
    func sellAll() async {
        let api = ScriptedManageAPI()
        api.tradeResult = sampleTradeResult(status: "confirmed", date: "2026-12-07")
        let model = make(api: api)
        model.side = .sell
        model.sellAll = true
        model.sellShares = "乱写的"
        model.date = "2026-12-07"
        #expect(await model.submit())
        #expect(api.calls == [.recordTrade(4, RecordTradeInput(kind: "sell", all: true, date: "2026-12-07"))])
        #expect(model.sharesError == nil)
    }

    @Test("全部卖出时日期不合格仍然拦下")
    func sellAllDateError() async {
        let api = ScriptedManageAPI()
        let model = make(api: api)
        model.side = .sell
        model.sellAll = true
        model.date = "2026-02-30"
        #expect(!(await model.submit()))
        #expect(model.dateError == "交易日期不存在")
        #expect(model.form.attention?.place == .date)
        #expect(api.calls.isEmpty)
    }

    @Test("换了方向，上一方向的错误不再显示")
    func switchingSidesClearsStaleErrors() async {
        let model = make()
        model.amount = "x"
        #expect(!(await model.submit()))
        #expect(model.amountError != nil)
        model.side = .sell
        model.sellShares = "1"
        #expect(await model.submit())
        #expect(model.amountError == nil)
    }

    // MARK: 失败

    @Test("失败：原话写在弹层里，填的内容留着，不通知页面")
    func failureStaysInTheForm() async {
        let api = ScriptedManageAPI()
        api.writeFailure = ApiError(status: 409, message: "还没有这只基金的净值，稍后再试")
        let toasts = ToastCenter()
        let saved = Counter()
        let model = make(api: api, toasts: toasts, saved: saved)
        model.amount = "100"
        #expect(!(await model.submit()))
        #expect(model.form.failure == "还没有这只基金的净值，稍后再试")
        #expect(model.amount == "100")
        #expect(toasts.toasts.isEmpty)
        #expect(saved.value == 0)
    }

    @Test("提交途中再点提交被忽略：不重新校验，也只发一次")
    func singleFlight() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let model = make(api: api)
        model.amount = "100"
        let first = Task { await model.submit() }
        #expect(await eventually { model.isSaving })
        model.amount = "-1"
        #expect(!(await model.submit()))
        #expect(model.amountError == nil)
        api.hold.release()
        #expect(await first.value)
        #expect(api.writes.count == 1)
    }
}
