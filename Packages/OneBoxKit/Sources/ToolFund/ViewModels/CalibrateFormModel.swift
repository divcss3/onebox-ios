import Foundation
import Observation
import OneBoxDesign

/// CalibrateFormModel 是「校准持仓」表单背后的状态，规则对应 Web 的 `CalibrateDialog.vue`：
/// 以最新净值日为准整体重置份额与持有收益；待确认的买入保留。输入框一开始是现在的值。
@MainActor @Observable
public final class CalibrateFormModel: Identifiable {
    public nonisolated let id = UUID()

    public var shares: String
    public var holdingReturn: String
    public private(set) var sharesError: String?
    public private(set) var holdingError: String?

    let form = FormState()

    private let fundID: Int
    private let api: any FundManageAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor () -> Void

    public init(fund: Fund, api: any FundManageAPI, toasts: ToastCenter, onSaved: @escaping @MainActor () -> Void) {
        fundID = fund.id
        shares = FundFormat.plain(fund.shares)
        holdingReturn = FundFormat.plain(fund.holdingReturn)
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var isSaving: Bool { form.isSaving }

    @discardableResult
    public func submit() async -> Bool {
        guard !form.isSaving else { return false }
        let checked = FundValidation.calibrate(shares: shares, holding: holdingReturn)
        sharesError = checked.sharesError
        holdingError = checked.holdingError
        guard let sharesValue = checked.shares, let holdingValue = checked.holding else {
            form.point(at: checked.sharesError != nil ? .shares : .holdingReturn)
            return false
        }
        let input = CalibrateInput(shares: sharesValue, holdingReturn: holdingValue)
        guard await form.run({ try await api.calibrate(id: fundID, input) }) else { return false }
        toasts.success(FundManageMessages.calibrated)
        onSaved()
        return true
    }
}
