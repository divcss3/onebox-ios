import OneBoxDesign
import SwiftUI

/// SettingFieldView 是一个设置项的输入框（有候选项时多一个菜单）；整组保存，不单独显示说明与状态行。
struct SettingFieldView: View {
    @Bindable var group: SettingGroupModel
    let field: SettingFieldModel
    var labelOverride: String?
    var mono: Bool?
    var keyboard: UIKeyboardType = .default
    /// showsLabel 为假时输入框不画标签（价格表的每一格，标签就是表头）。
    var showsLabel = true
    /// layout 为空时按设置项自己的档位排（`SettingLayout.placement`）；价格表这类自己排版的地方传 `.stacked`。
    var layout: FieldLayout?

    private var setting: SettingItem { field.setting }

    private var fieldLayout: FieldLayout {
        if let layout { return layout }
        switch SettingLayout.placement(for: setting.key, isListed: setting.isListed, isSecret: setting.kind == .secret)
        {
        case .inline(let boxWidth): return .inline(boxWidth: boxWidth)
        case .stacked: return .stacked
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            OneBoxTextField(
                labelOverride ?? setting.label,
                text: Binding(
                    get: { field.draft },
                    set: { group.setDraft(setting.key, value: $0) }
                ),
                placeholder: setting.placeholder,
                error: group.error(for: setting.key).isEmpty ? nil : group.error(for: setting.key),
                keyboard: keyboard,
                mono: mono ?? setting.isMono,
                showsLabel: showsLabel,
                layout: fieldLayout,
                identifier: "system.field.\(setting.key)",
                suffix: {
                    if setting.isListed {
                        ChoiceMenu(group: group, field: field)
                    }
                }
            )
            .disabled(group.formDisabled)

            if setting.isListed, field.choicesFailed {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        failureNote
                        reloadButton
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        failureNote
                        reloadButton
                    }
                }
            }
        }
    }

    private var failureNote: some View {
        Text(field.choiceNote)
            .font(Typography.rowDetail)
            .foregroundStyle(Color.danger)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("system.field.\(field.id).choices")
    }

    private var reloadButton: some View {
        OneBoxButton(
            SystemMessages.reloadChoices, variant: .plain, size: .small,
            isLoading: field.choicesState == .loading
        ) {
            Task { await field.loadChoices() }
        }
        .disabled(group.formDisabled)
        .accessibilityLabel(SystemMessages.reloadChoicesLabel(setting.label))
        .accessibilityIdentifier("system.field.\(field.id).reload")
    }
}

/// ChoiceMenu 是输入框右侧的候选项菜单：选一项只是填进输入框，不保存。
private struct ChoiceMenu: View {
    let group: SettingGroupModel
    let field: SettingFieldModel

    var body: some View {
        Menu {
            ForEach(field.menuChoices) { choice in
                Button {
                    group.setDraft(field.id, value: choice.value)
                } label: {
                    if choice.value == field.trimmed {
                        Label(choice.label, systemImage: "checkmark")
                    } else {
                        Text(choice.label)
                    }
                }
            }
        } label: {
            Image(systemName: "chevron.up.chevron.down")
                .font(.body.weight(.semibold))
                .foregroundStyle(Token.accent)
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .accessibilityLabel(SystemMessages.pickChoiceLabel(field.setting.label))
        .accessibilityIdentifier("system.field.\(field.id).menu")
    }
}
