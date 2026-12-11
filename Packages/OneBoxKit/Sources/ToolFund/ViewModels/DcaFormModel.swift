import Foundation
import Observation
import OneBoxDesign

/// DcaFormModel 是「定投」表单背后的状态，规则对应 Web 的 `DcaDialog.vue`：每个开放日定投多少元，0 表示关闭。
@MainActor @Observable
public final class DcaFormModel: Identifiable {
    public nonisolated let id = UUID()

    public var amount: String
    public private(set) var amountError: String?

    let form = FormState()

    private let fundID: Int
    private let api: any FundManageAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor () -> Void

    public init(fund: Fund, api: any FundManageAPI, toasts: ToastCenter, onSaved: @escaping @MainActor () -> Void) {
        fundID = fund.id
        amount = FundFormat.plain(fund.dcaAmount)
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var isSaving: Bool { form.isSaving }

    @discardableResult
    public func submit() async -> Bool {
        guard !form.isSaving else { return false }
        let checked = FundValidation.dcaRequired(amount)
        amountError = checked.error
        guard let value = checked.value else {
            form.point(at: .dca)
            return false
        }
        let input = UpdateFundInput(dcaAmount: value)
        guard await form.run({ try await api.updateFund(id: fundID, input) }) else { return false }
        toasts.success(value == 0 ? FundManageMessages.dcaOff : FundManageMessages.dcaUpdated)
        onSaved()
        return true
    }
}
