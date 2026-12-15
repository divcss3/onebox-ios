import OneBoxDesign
import SwiftUI

/// GroupSettingsFormView 是通用设置组表单：按宽度档位排字段、整组保存，对齐 Web `SettingsGroupForm.vue`。
struct GroupSettingsFormView: View {
    @Bindable var group: SettingGroupModel

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if let balance = group.balance, group.id != "deepseek" {
                    GroupBalanceBarView(model: balance, groupID: group.id)
                }
                ForEach(SettingLayout.fieldRows(for: group.fields)) { row in
                    switch row {
                    case .single(let field):
                        fieldCell(field, width: SettingLayout.width(for: field.id))
                    case .pair(let left, let right):
                        AdaptivePairRow {
                            fieldCell(left, width: SettingLayout.width(for: left.id))
                            fieldCell(right, width: SettingLayout.width(for: right.id))
                        }
                    }
                }
                if let test = group.test {
                    GroupTestView(model: test)
                        .padding(.top, Spacing.sm)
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
            .padding(Spacing.lg)
            .disabled(group.formDisabled)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.group.\(group.id)")
    }

    @ViewBuilder
    private func fieldCell(_ field: SettingFieldModel, width: SettingFieldWidth) -> some View {
        SettingFieldView(group: group, field: field)
            .frame(
                maxWidth: width == .full ? .infinity : SettingLayout.mediumMinWidth,
                alignment: .leading
            )
            .frame(width: width == .narrow ? SettingLayout.narrowWidth : nil)
    }
}

/// AdaptivePairRow 在横排放得下时并排，否则各占一行。
private struct AdaptivePairRow<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.lg) { content() }
            VStack(alignment: .leading, spacing: Spacing.lg) { content() }
        }
    }
}
