import Foundation
import Observation
import OneBoxDesign

/// SettingGroupModel 管一组设置：每一项各有自己的模型，有余额的组多一个余额，能发测试的组多一个测试。
///
/// 余额与候选项是向第三方现查的，所以不在读到设置时就查，而是用户走进这一组（`start`）才查，只查一次；
/// 之后只有这一组的密钥变了（保存了新 Key）才重查，别的组、别的设置项保存都不牵连它们。
@MainActor @Observable
public final class SettingGroupModel: Identifiable {
    public private(set) var group: SettingGroup
    public private(set) var fields: [SettingFieldModel]
    public private(set) var balance: BalanceModel?
    public private(set) var test: GroupTestModel?

    private let api: any SystemAPI
    private let toasts: ToastCenter
    private let onUpdated: @MainActor (SettingsPayload) -> Void
    @ObservationIgnored private var started = false

    /// id 是这一组的 id，一个模型一辈子不变；存成 `nonisolated let` 是因为 `Identifiable` 的要求不在主线程上。
    public nonisolated let id: String

    public init(
        group: SettingGroup, api: any SystemAPI, toasts: ToastCenter,
        onUpdated: @escaping @MainActor (SettingsPayload) -> Void
    ) {
        id = group.id
        self.group = group
        self.api = api
        self.toasts = toasts
        self.onUpdated = onUpdated
        fields = group.settings.map { SettingFieldModel(setting: $0, api: api, toasts: toasts, onUpdated: onUpdated) }
        balance = group.balance ? BalanceModel(groupID: group.id, title: group.title, api: api) : nil
        test = group.test ? GroupTestModel(groupID: group.id, api: api) : nil
    }

    /// start 在用户走进这一组时调：第一次把余额与候选项查一遍，之后再调什么也不做。
    public func start() {
        guard !started else { return }
        started = true
        queryEverything()
    }

    /// adopt 收下服务器说的这一组的新状态：设置项按键复用自己的模型（草稿因此保住），服务器新增的项补上、去掉的项撤掉；
    /// 这一组的密钥变了，而且用户已经看过这一组，就重查余额与候选项。
    func adopt(_ next: SettingGroup) {
        let changedCredential = next.credential != group.credential
        let existing = Dictionary(fields.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        fields = next.settings.map { item in
            if let model = existing[item.key] {
                model.adopt(item)
                return model
            }
            return SettingFieldModel(setting: item, api: api, toasts: toasts, onUpdated: onUpdated)
        }
        if next.balance {
            balance = balance ?? BalanceModel(groupID: next.id, title: next.title, api: api)
        } else {
            balance = nil
        }
        if next.test {
            test = test ?? GroupTestModel(groupID: next.id, api: api)
        } else {
            test = nil
        }
        group = next
        if changedCredential, started { queryEverything() }
    }

    /// queryEverything 查这一组的余额与每个有来源的设置项的候选项；各查各的，互不等待。
    /// 查询不跟着页面的出现与消失走：退回上一页再进来，在路上的结果照样落进模型，不必重查。
    private func queryEverything() {
        if let balance {
            Task { await balance.load() }
        }
        for field in fields where field.setting.isListed {
            Task { await field.loadChoices() }
        }
    }
}
