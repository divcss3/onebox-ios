import Foundation
import Observation
import OneBoxDesign

/// RenameFormModel 是「改名」表单背后的状态，规则对应 Web 的 `RenameDialog.vue`：名字 1 到 60 个字符，输入框一开始是现在的名字。
@MainActor @Observable
public final class RenameFormModel: Identifiable {
    public nonisolated let id = UUID()

    public var name: String
    public private(set) var nameError: String?

    let form = FormState()

    private let fundID: Int
    private let api: any FundManageAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor () -> Void

    public init(fund: Fund, api: any FundManageAPI, toasts: ToastCenter, onSaved: @escaping @MainActor () -> Void) {
        fundID = fund.id
        name = fund.name
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var isSaving: Bool { form.isSaving }

    @discardableResult
    public func submit() async -> Bool {
        guard !form.isSaving else { return false }
        nameError = FundValidation.nameRequired(name)
        if nameError != nil {
            form.point(at: .name)
            return false
        }
        let input = UpdateFundInput(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard await form.run({ try await api.updateFund(id: fundID, input) }) else { return false }
        toasts.success(FundManageMessages.renamed)
        onSaved()
        return true
    }
}
