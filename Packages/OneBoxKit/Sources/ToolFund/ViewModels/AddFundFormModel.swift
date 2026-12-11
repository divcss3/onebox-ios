import Foundation
import Observation
import OneBoxDesign

/// AddFundFormModel 是「添加基金」表单背后的状态，规则对应 Web 的 `AddFundDialog.vue`：
/// 基金代码必填；名称留空由服务器按代码去查；份额与持有收益是从基金 App 抄来的，两个都不填就只建基金、不建仓。
@MainActor @Observable
public final class AddFundFormModel: Identifiable {
    /// 与 `Identifiable` 配合，让 `.sheet(item:)` 每次新开表单都是一个新的弹层。
    public nonisolated let id = UUID()

    public var code = ""
    public var name = ""
    public var shares = ""
    public var holdingReturn = ""
    public var dcaAmount = ""

    public private(set) var codeError: String?
    public private(set) var nameError: String?
    public private(set) var sharesError: String?
    public private(set) var holdingReturnError: String?
    public private(set) var dcaError: String?

    let form = FormState()

    private let api: any FundManageAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor () -> Void

    public init(api: any FundManageAPI, toasts: ToastCenter, onSaved: @escaping @MainActor () -> Void) {
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    public var isSaving: Bool { form.isSaving }

    /// submit 校验并提交；成功返回 true（调用方据此关掉弹层）。校验不过时把错误写到各自的输入框，并让界面滚到第一处。
    @discardableResult
    public func submit() async -> Bool {
        guard !form.isSaving else { return false }
        guard let input = validated() else { return false }
        guard await form.run({ try await api.addFund(input) }) else { return false }
        toasts.success(FundManageMessages.added)
        onSaved()
        return true
    }

    /// validated 逐项校验并拼出请求体；不合格返回 nil。所有项都要看一遍，错误一次全显示出来。
    func validated() -> AddFundInput? {
        codeError = FundValidation.fundCode(code)
        nameError = FundValidation.nameOptional(name)
        let sharesChecked = FundValidation.sharesOptional(shares)
        sharesError = sharesChecked.error
        let holdingChecked = FundValidation.holdingReturnOptional(holdingReturn)
        holdingReturnError = holdingChecked.error
        let dcaChecked = FundValidation.dcaOptional(dcaAmount)
        dcaError = dcaChecked.error
        // 两项各自合格但互相矛盾时，错误记在持有收益上（与 Web 一致）。
        if let pair = FundValidation.addFundHoldingPair(shares: sharesChecked.value, holding: holdingChecked.value) {
            holdingReturnError = pair
        }
        if let place = firstError() {
            form.point(at: place)
            return nil
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return AddFundInput(
            code: code.trimmingCharacters(in: .whitespacesAndNewlines), name: trimmedName.isEmpty ? nil : trimmedName,
            shares: sharesChecked.value, holdingReturn: holdingChecked.value, dcaAmount: dcaChecked.value)
    }

    private func firstError() -> FundFormPlace? {
        if codeError != nil { return .code }
        if nameError != nil { return .name }
        if sharesError != nil { return .shares }
        if holdingReturnError != nil { return .holdingReturn }
        if dcaError != nil { return .dca }
        return nil
    }
}
