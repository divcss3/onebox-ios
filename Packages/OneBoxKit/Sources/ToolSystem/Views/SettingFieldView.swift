import OneBoxDesign
import SwiftUI

/// SettingFieldView 是一个设置项的输入框：整组保存，不单独显示说明与状态行。
struct SettingFieldView: View {
    @Bindable var group: SettingGroupModel
    let field: SettingFieldModel

    private var setting: SettingItem { field.setting }

    private var fieldLayout: FieldLayout {
        switch SettingLayout.placement(for: setting.key, isSecret: setting.kind == .secret) {
        case .inline(let boxWidth): return .inline(boxWidth: boxWidth)
        case .stacked: return .stacked
        }
    }

    var body: some View {
        OneBoxTextField(
            setting.label,
            text: Binding(
                get: { field.draft },
                set: { group.setDraft(setting.key, value: $0) }
            ),
            placeholder: setting.placeholder,
            error: group.error(for: setting.key).isEmpty ? nil : group.error(for: setting.key),
            mono: setting.isMono,
            layout: fieldLayout,
            identifier: "system.field.\(setting.key)"
        )
        .disabled(group.formDisabled)
    }
}
