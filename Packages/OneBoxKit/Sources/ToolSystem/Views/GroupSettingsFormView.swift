import OneBoxDesign
import SwiftUI

/// GroupSettingsFormView 是通用设置组表单：字段按长短排成一张卡片、整组保存，对齐 Web `SettingsGroupForm.vue`。
/// 短值（间隔小时数、模型名）是标签在左、框在右的一行，长的（密钥、网址）与带候选项菜单的是标签在上、框占满一行，
/// 排法见 `SettingLayout.placement`；余额、发送测试与保存按钮各是卡片外的一块，不再塞进同一张卡里。
struct GroupSettingsFormView: View {
    @Bindable var group: SettingGroupModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if let balance = group.balance, group.id != "deepseek" {
                GroupBalanceBarView(model: balance, groupID: group.id)
            }
            SystemFormCard {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(group.fields) { field in
                        SettingFieldView(group: group, field: field)
                    }
                }
            }
            if let test = group.test {
                GroupTestView(model: test)
            }
            if !group.groupError.isEmpty {
                Text(group.groupError)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("system.group.\(group.id).error")
            }
            GroupFormFooterView(
                groupID: group.id,
                showRestore: group.hasDefault,
                canRestore: group.canRestoreDefault,
                canSave: group.dirty,
                saving: group.isSaving,
                disabled: group.formDisabled,
                onRestore: { group.restoreDefaults() },
                onSave: { Task { await group.save() } }
            )
        }
        .disabled(group.formDisabled)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.group.\(group.id)")
    }
}
