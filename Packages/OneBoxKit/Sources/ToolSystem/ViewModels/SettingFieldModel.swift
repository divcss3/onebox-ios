import Foundation
import Observation

/// SettingFieldModel 管一个设置项的草稿；保存由 `SettingGroupModel` 整组一次完成。
@MainActor @Observable
public final class SettingFieldModel: Identifiable {
    public private(set) var setting: SettingItem
    public var draft: String

    public nonisolated let id: String

    init(setting: SettingItem) {
        id = setting.key
        self.setting = setting
        draft = setting.value
    }

    var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    func adopt(_ item: SettingItem) {
        setting = item
    }
}
