import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 流水弹层的读取与撤销，逐条对应 Web 的 `TransactionsDialog.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct TransactionsModelTests {
    private let first = sampleTransaction(id: 21, kind: "dca", status: "pending", tradeDate: "2026-12-08")
    private let second = sampleTransaction(id: 18, kind: "dca", status: "confirmed", tradeDate: "2026-12-05")

    private func make(
        _ api: ScriptedManageAPI, toasts: ToastCenter = ToastCenter(), changed: Counter = Counter()
    ) -> TransactionsModel {
        TransactionsModel(fundID: 4, reader: api, writer: api, toasts: toasts, onChanged: { changed.bump() })
    }

    @Test("读到之前是「正在加载」")
    func loadingFirst() {
        #expect(make(ScriptedManageAPI()).state.isLoading)
    }

    @Test("读到了：按这只基金的编号问，列表就是服务器给的顺序")
    func loads() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first, second]) }
        let model = make(api)
        await model.load()
        #expect(model.state.value == [first, second])
        #expect(api.calls == [.transactions(4)])
        #expect(model.failure == nil)
    }

    @Test("读失败：写下服务器的原话；换成能读之后重试就好了")
    func failureThenRetry() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .failure(ApiError(status: 500, message: "基金服务暂时读不出流水")) }
        let model = make(api)
        await model.load()
        #expect(model.state.failureMessage == "基金服务暂时读不出流水")
        api.transactionsAnswer = { .success([first]) }
        await model.load()
        #expect(model.state.value == [first])
    }

    @Test("读失败之后点重试：一开始就回到「正在加载」，不留着旧的失败")
    func retryGoesBackToLoading() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .failure(ApiError(status: 500, message: "基金服务暂时读不出流水")) }
        let model = make(api)
        await model.load()
        #expect(model.state.failureMessage == "基金服务暂时读不出流水")
        api.secondReadHold.isOn = true
        api.transactionsAnswer = { .success([first]) }
        let retry = Task { await model.load() }
        #expect(await eventually { api.calls.count == 2 })
        #expect(model.state.isLoading)
        api.secondReadHold.release()
        await retry.value
        #expect(model.state.value == [first])
    }

    @Test("读取被取消不算失败：停在原来的状态，不写失败原因")
    func cancelledReadIsNotAFailure() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .failure(CancellationError()) }
        let model = make(api)
        await model.load()
        #expect(model.state.isLoading)
        #expect(model.state.failureMessage == nil)
    }

    @Test("两次读取重叠：先发出的那次晚回来，不盖掉后发出的")
    func lateOldReadIsDropped() async {
        let api = ScriptedManageAPI()
        api.firstReadHold.isOn = true
        api.transactionsAnswer = { .success([first]) }
        let model = make(api)
        let older = Task { await model.load() }
        #expect(await eventually { api.calls.count == 1 })
        api.transactionsAnswer = { .success([second]) }
        await model.load()
        #expect(model.state.value == [second])
        api.firstReadHold.release()
        await older.value
        #expect(model.state.value == [second])
    }

    @Test("撤销成功：删的是这一笔；提示「已撤销」、通知页面、列表重读后只剩另一笔")
    func revokeSucceeds() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first, second]) }
        let toasts = ToastCenter()
        let changed = Counter()
        let model = make(api, toasts: toasts, changed: changed)
        await model.load()
        api.transactionsAnswer = { .success([second]) }
        #expect(await model.revoke(first))
        #expect(api.writes == [.deleteTransaction(21)])
        #expect(toastTexts(toasts, .success) == ["已撤销"])
        #expect(changed.value == 1)
        #expect(model.state.value == [second])
        #expect(model.revokingID == nil)
        #expect(model.failure == nil)
        #expect(api.calls.filter { $0 == .transactions(4) }.count == 2)
    }

    @Test("撤销成功之后重读失败：那一笔也已经从列表里拿掉了")
    func revokedRowGoesEvenIfTheReloadFails() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first, second]) }
        let model = make(api)
        await model.load()
        api.transactionsAnswer = { .failure(ApiError(status: 500, message: "基金服务暂时读不出流水")) }
        #expect(await model.revoke(first))
        #expect(model.state.value == [second])
    }

    @Test("撤销失败：列表原样，原因写在弹层里，不弹提示、不通知页面；换成能撤之后再撤，原因消失")
    func revokeFailure() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first, second]) }
        api.writeFailure = ApiError(status: 409, message: "这笔流水已经确认，不能撤销")
        let toasts = ToastCenter()
        let changed = Counter()
        let model = make(api, toasts: toasts, changed: changed)
        await model.load()
        #expect(!(await model.revoke(first)))
        #expect(model.failure == "这笔流水已经确认，不能撤销")
        #expect(model.state.value == [first, second])
        #expect(model.revokingID == nil)
        #expect(toasts.toasts.isEmpty)
        #expect(changed.value == 0)

        api.writeFailure = nil
        #expect(await model.revoke(first))
        #expect(model.failure == nil)
    }

    @Test("取消与门禁挡下不算撤销失败：弹层里什么都不写")
    func cancellationAndGateRefusalAreSilent() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first]) }
        let model = make(api)
        await model.load()
        api.writeFailure = CancellationError()
        #expect(!(await model.revoke(first)))
        #expect(model.failure == nil)
        api.writeFailure = ApiError(status: 401, message: "请先登录")
        #expect(!(await model.revoke(first)))
        #expect(model.failure == nil)
        #expect(model.revokingID == nil)
    }

    @Test("新的撤销一开始，上一次的失败原因就收起来，哪怕这一次被门禁挡下")
    func aNewRevokeClearsTheOldFailureAtOnce() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first]) }
        api.writeFailure = ApiError(status: 409, message: "这笔流水已经确认，不能撤销")
        let model = make(api)
        await model.load()
        #expect(!(await model.revoke(first)))
        #expect(model.failure == "这笔流水已经确认，不能撤销")
        api.writeFailure = ApiError(status: 401, message: "请先登录")
        #expect(!(await model.revoke(first)))
        #expect(model.failure == nil)
    }

    @Test("同一刻只撤一笔：途中再撤另一笔被忽略")
    func oneRevokeAtATime() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first, second]) }
        let model = make(api)
        await model.load()
        api.hold.isOn = true
        let running = Task { await model.revoke(first) }
        #expect(await eventually { model.revokingID == 21 })
        #expect(!(await model.revoke(second)))
        api.hold.release()
        #expect(await running.value)
        #expect(api.writes == [.deleteTransaction(21)])
    }

    @Test("重读成功会清掉上一次撤销失败的原因")
    func reloadClearsTheFailure() async {
        let api = ScriptedManageAPI()
        api.transactionsAnswer = { .success([first]) }
        api.writeFailure = writeFailure
        let model = make(api)
        await model.load()
        _ = await model.revoke(first)
        #expect(model.failure != nil)
        await model.load()
        #expect(model.failure == nil)
    }
}
