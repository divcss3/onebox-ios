import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// SettingFieldModel 管一个设置项：输入框里的草稿、保存与清除、候选项。行为逐条对齐 Web 的 `SettingField.vue`。
///
/// 一个设置项从读到设置起就有它的模型，之后每次保存换回来的整份设置只更新 `setting`，不碰草稿：
/// 别的输入框里敲了一半的字不会因为这一项保存了就丢。只有这一项自己保存成功时，草稿才换成服务器存下的值。
@MainActor @Observable
public final class SettingFieldModel: Identifiable {
    /// setting 是服务器说的这一项此刻的样子。
    public private(set) var setting: SettingItem
    /// draft 是输入框里放的字：直接显示，密钥也一样（红线 18）。
    public var draft: String
    public private(set) var isSaving = false
    /// failure 是保存失败的原因，写在输入框下面盖掉提示；下一次保存开始时清掉。
    public private(set) var failure: String?

    public private(set) var choices: [OptionChoice] = []
    public private(set) var choicesState: ChoicesState = .loading
    /// choiceNote 是服务器对候选项说的话：取不到时是原因，取到了也可能带一句降级的说明。
    public private(set) var choiceNote = ""

    private let api: any SystemAPI
    private let toasts: ToastCenter
    private let onUpdated: @MainActor (SettingsPayload) -> Void
    /// choiceGate 让每次取候选项领一张票：换了 Key 重取时，旧的请求可能还没回来，晚到的旧答案不能盖掉新的。
    private let choiceGate = LatestGate()

    /// id 是设置项的键，一个模型一辈子不变；存成 `nonisolated let` 是因为 `Identifiable` 的要求不在主线程上。
    public nonisolated let id: String

    public init(
        setting: SettingItem, api: any SystemAPI, toasts: ToastCenter,
        onUpdated: @escaping @MainActor (SettingsPayload) -> Void
    ) {
        id = setting.key
        self.setting = setting
        draft = setting.value
        self.api = api
        self.toasts = toasts
        self.onUpdated = onUpdated
    }

    // MARK: 草稿

    /// trimmed 是去掉首尾空白的草稿：服务器也会去掉，所以比较与判断「清空」都按它。
    var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// canSave 为真时有可以保存的东西：和现在的值一样（首尾空白不算）就没有；清空也算一处改动，保存它就是清除。
    public var canSave: Bool { trimmed != setting.value }

    /// adopt 收下服务器说的新状态，草稿不动。
    func adopt(_ item: SettingItem) {
        setting = item
    }

    /// pick 把候选项菜单里选的值填进输入框：只是填，不保存，用户还可以接着改。
    public func pick(_ value: String) {
        draft = value
    }

    // MARK: 保存

    /// save 保存这一项：写成新值，清空了就是清除（有默认值回到默认值）。
    /// 失败写在输入框下面（`failure`），不弹提示，敲的字原样留着，改一改可以再试。
    public func save() async {
        guard !isSaving, canSave else { return }
        let clearing = trimmed.isEmpty
        await submit(
            clearing ? SettingsChange(resets: [setting.key]) : SettingsChange(values: [setting.key: draft]),
            clearing: clearing)
    }

    /// restoreDefault 一键回到默认值：和「清空输入框再保存」是同一件事，不看框里敲了什么。
    public func restoreDefault() async {
        guard !isSaving, setting.canRestoreDefault else { return }
        await submit(SettingsChange(resets: [setting.key]), clearing: true)
    }

    private func submit(_ change: SettingsChange, clearing: Bool) async {
        isSaving = true
        failure = nil
        // 提示用「保存前」的默认值判断：清除之后回的新状态里，这一项已经是默认的样子了。
        let toastMessage =
            clearing
            ? (setting.clearsToNothing ? SystemMessages.cleared : SystemMessages.restored)
            : SystemMessages.saved
        let key = setting.key
        let payload: SettingsPayload
        do {
            payload = try await api.update(change)
        } catch is CancellationError {
            isSaving = false
            return
        } catch  where isGateRefusal(error) {
            // 门禁挡下：认证流程会接手重新敲门，这里再写一句「请先登录」只会添乱。
            isSaving = false
            return
        } catch {
            isSaving = false
            failure = describeError(error)
            return
        }
        isSaving = false
        // 框里放服务器存下的值（它会去掉首尾空白，清除之后是默认值或空）。
        draft = payload.groups.lazy.flatMap(\.settings).first { $0.key == key }?.value ?? ""
        toasts.success(toastMessage)
        onUpdated(payload)
    }

    // MARK: 候选项

    /// loadChoices 取候选项；没有候选项来源的项什么也不做。
    /// 重取的时候旧的候选项留着：菜单不闪，用户已经选下的也不会因此掉。
    public func loadChoices() async {
        guard setting.isListed else { return }
        let ticket = choiceGate.begin()
        choicesState = .loading
        do {
            let payload = try await api.options(setting.optionsFrom)
            guard choiceGate.isCurrent(ticket) else { return }
            choices = payload.options
            choiceNote = payload.message
            choicesState = ChoicesState(payload.state)
        } catch is CancellationError {
            return
        } catch {
            guard choiceGate.isCurrent(ticket) else { return }
            choices = []
            choiceNote = describeError(error)
            choicesState = .failed
        }
    }

    /// menuChoices 是菜单里的各项（见 `ChoiceList.menu`）。
    public var menuChoices: [OptionChoice] {
        ChoiceList.menu(choices: choices, draft: draft, state: choicesState)
    }

    /// choiceStatus 是菜单下的状态行。
    public var choiceStatus: String {
        ChoiceList.status(state: choicesState, note: choiceNote, count: choices.count)
    }
}
