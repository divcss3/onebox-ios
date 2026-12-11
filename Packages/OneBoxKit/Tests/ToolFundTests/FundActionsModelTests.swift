import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFund

/// 持仓页与详情页上直接做的几件事：撤销待确认、归档、恢复、彻底删除。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FundActionsModelTests {
    private let pending = PendingItem(id: 21, kind: "dca", tradeDate: "2026-12-08", amount: 100, shares: nil)
    private let archivedFund = sampleArchived(id: 9)

    private func make(_ api: ScriptedManageAPI, toasts: ToastCenter = ToastCenter(), changed: Counter = Counter())
        -> FundActionsModel
    {
        FundActionsModel(api: api, context: fundContext(toasts: toasts), onChanged: { changed.bump() })
    }

    /// check 做一件事，核对：调的是哪个接口、弹的是哪句成功提示、页面被通知了一次、忙的标记已收回。
    private func check(
        _ call: ScriptedManageAPI.Call, toast: String, _ action: (FundActionsModel) async -> Bool
    ) async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let changed = Counter()
        let model = make(api, toasts: toasts, changed: changed)
        #expect(await action(model))
        #expect(api.calls == [call])
        #expect(toastTexts(toasts, .success) == [toast])
        #expect(changed.value == 1)
        #expect(!model.isBusy)
    }

    @Test("撤销待确认的流水")
    func revoke() async {
        await check(.deleteTransaction(21), toast: "已撤销") { await $0.revoke(pending) }
    }

    @Test("归档")
    func archive() async {
        await check(.archive(5), toast: "已归档") { await $0.archive(sampleFund(id: 5)) }
    }

    @Test("恢复已归档的基金")
    func restore() async {
        await check(.restore(9), toast: "已恢复") { await $0.restore(archivedFund) }
    }

    @Test("彻底删除已归档的基金")
    func remove() async {
        await check(.remove(9), toast: "已彻底删除") { await $0.remove(archivedFund) }
    }

    @Test("失败：弹一条错误提示（服务器的原话），不弹成功、不通知页面，忙的标记收回")
    func failureShowsAToast() async {
        let api = ScriptedManageAPI()
        api.writeFailure = writeFailure
        let toasts = ToastCenter()
        let changed = Counter()
        let model = make(api, toasts: toasts, changed: changed)
        #expect(!(await model.archive(sampleFund(id: 5))))
        #expect(toastTexts(toasts, .error) == ["基金服务暂时无法保存"])
        #expect(toastTexts(toasts, .success).isEmpty)
        #expect(changed.value == 0)
        #expect(!model.isBusy)
    }

    @Test("取消与门禁挡下什么提示都不弹")
    func cancellationAndGateRefusalAreSilent() async {
        let api = ScriptedManageAPI()
        let toasts = ToastCenter()
        let changed = Counter()
        let model = make(api, toasts: toasts, changed: changed)
        api.writeFailure = CancellationError()
        #expect(!(await model.revoke(pending)))
        api.writeFailure = ApiError(status: 401, message: "请先登录")
        #expect(!(await model.restore(archivedFund)))
        #expect(toasts.toasts.isEmpty)
        #expect(changed.value == 0)
    }

    @Test("忙着时再点别的按钮直接忽略：只发一个请求")
    func oneThingAtATime() async {
        let api = ScriptedManageAPI()
        api.hold.isOn = true
        let changed = Counter()
        let model = make(api, changed: changed)
        let running = Task { await model.archive(sampleFund(id: 5)) }
        #expect(await eventually { model.isBusy })
        #expect(!(await model.remove(archivedFund)))
        #expect(!(await model.revoke(pending)))
        api.hold.release()
        #expect(await running.value)
        #expect(api.writes == [.archive(5)])
        #expect(changed.value == 1)
    }
}
