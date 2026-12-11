import Foundation
import Observation
import OneBoxDesign

/// TradeSide 是买入还是卖出。
public enum TradeSide: String, CaseIterable, Sendable {
    case buy, sell

    public var title: String {
        switch self {
        case .buy: FundManageMessages.buy
        case .sell: FundManageMessages.sell
        }
    }
}

/// TradeFormModel 是「买入·卖出」表单背后的状态，规则对应 Web 的 `TradeDialog.vue`：
/// 买入填金额；卖出填份额，或者勾「全部卖出」；交易日期可空，由服务器按此刻定（15:00 前当天，之后下一个开放日）。
/// 「今天」用服务器给的 `today`，不用手机的日期：日期不能晚于它。
@MainActor @Observable
public final class TradeFormModel: Identifiable {
    public nonisolated let id = UUID()

    public var side: TradeSide = .buy
    public var amount = ""
    public var sellShares = ""
    public var sellAll = false
    public var date = ""

    public private(set) var amountError: String?
    public private(set) var sharesError: String?
    public private(set) var dateError: String?

    let form = FormState()

    private let fundID: Int
    private let today: String
    private let api: any FundManageAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor () -> Void

    public init(
        fund: Fund, today: String, api: any FundManageAPI, toasts: ToastCenter, onSaved: @escaping @MainActor () -> Void
    ) {
        fundID = fund.id
        self.today = today
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var isSaving: Bool { form.isSaving }

    /// submit 校验并提交；成功返回 true。三处错误一次写全：先看日期，再看金额或份额。
    @discardableResult
    public func submit() async -> Bool {
        guard !form.isSaving else { return false }
        guard let input = validated() else { return false }
        let side = side
        var outcome: RecordTradeResult?
        guard await form.run({ outcome = try await api.recordTrade(id: fundID, input) }), let recorded = outcome else {
            return false
        }
        toasts.success(
            FundManageMessages.tradeRecorded(
                sideTitle: side.title, date: recorded.transaction.tradeDate,
                pending: recorded.transaction.status == "pending"))
        onSaved()
        return true
    }

    func validated() -> RecordTradeInput? {
        amountError = nil
        sharesError = nil
        let dateChecked = FundValidation.tradeDateOptional(date, today: today)
        dateError = dateChecked.error
        switch side {
        case .buy:
            let checked = FundValidation.buyAmount(amount)
            amountError = checked.error
            guard let value = checked.value, dateChecked.error == nil else {
                form.point(at: amountError != nil ? .amount : .date)
                return nil
            }
            return RecordTradeInput(kind: "buy", amount: value, date: dateChecked.value)
        case .sell:
            // 全部卖出不需要份额，份额框也不校验。
            if sellAll {
                guard dateChecked.error == nil else {
                    form.point(at: .date)
                    return nil
                }
                return RecordTradeInput(kind: "sell", all: true, date: dateChecked.value)
            }
            let checked = FundValidation.sellShares(sellShares)
            sharesError = checked.error
            guard let value = checked.value, dateChecked.error == nil else {
                form.point(at: sharesError != nil ? .shares : .date)
                return nil
            }
            return RecordTradeInput(kind: "sell", shares: value, date: dateChecked.value)
        }
    }
}
