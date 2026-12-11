import OneBoxDesign
import SwiftUI

/// SettingFieldView 是一个设置项：输入框（密钥也直接显示值）、有候选项来源的多一个菜单与状态行、谁更新的、保存与恢复默认。
/// 保存失败的原因写在输入框下面、盖掉提示；成功是一条「已保存」提示（由模型发）。
struct SettingFieldView: View {
    let field: SettingFieldModel

    var body: some View {
        @Bindable var field = field
        let setting = field.setting
        VStack(alignment: .leading, spacing: Spacing.md) {
            OneBoxTextField(
                setting.label, text: $field.draft, placeholder: setting.placeholder, hint: setting.hint,
                error: field.failure, identifier: "system.field.\(setting.key)",
                onSubmit: { Task { await field.save() } }
            ) {
                if setting.isListed {
                    ChoiceMenu(field: field)
                }
            }
            if setting.isListed {
                ChoiceStatusRow(field: field)
            }
            if let status = setting.status() {
                Text(status)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.field.\(setting.key).status")
            }
            actions
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.setting.\(setting.key)")
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm) { buttons }
            VStack(alignment: .leading, spacing: Spacing.sm) { buttons }
        }
    }

    /// buttons 是保存与恢复默认：保存用次要玻璃，一页有好几个设置项，主要按钮一页只能有一个。
    @ViewBuilder private var buttons: some View {
        let setting = field.setting
        OneBoxButton(
            SystemMessages.save, variant: .secondary, size: .small, isLoading: field.isSaving
        ) {
            Task { await field.save() }
        }
        .disabled(!field.canSave || field.isSaving)
        .accessibilityLabel(SystemMessages.saveLabel(setting.label))
        .accessibilityIdentifier("system.field.\(setting.key).save")
        if setting.canRestoreDefault {
            OneBoxButton(SystemMessages.restoreDefault, variant: .plain, size: .small) {
                Task { await field.restoreDefault() }
            }
            .disabled(field.isSaving)
            .accessibilityLabel(SystemMessages.restoreDefaultLabel(setting.label))
            .accessibilityIdentifier("system.field.\(setting.key).restore")
        }
    }
}

/// ChoiceMenu 是输入框右侧的候选项菜单：选一项只是填进输入框，不保存；候选项只是参考，输入框里仍可以写别的。
private struct ChoiceMenu: View {
    let field: SettingFieldModel

    var body: some View {
        Menu {
            ForEach(field.menuChoices) { choice in
                Button {
                    field.pick(choice.value)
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

/// ChoiceStatusRow 是候选项菜单下的状态行与「重新加载」：取不到时是红字写原因，平时是项数或服务器的降级说明。
private struct ChoiceStatusRow: View {
    let field: SettingFieldModel

    private var isFailed: Bool { field.choicesState == .failed }

    var body: some View {
        // 无障碍字号下状态与按钮并排会把状态挤成一字一行：按钮换到状态下面。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                status
                reload
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                status
                reload
            }
        }
    }

    private var status: some View {
        Text(field.choiceStatus)
            .font(Typography.rowDetail)
            .foregroundStyle(isFailed ? Color.danger : Color.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("system.field.\(field.id).choices")
    }

    private var reload: some View {
        OneBoxButton(
            SystemMessages.reloadChoices, variant: .plain, size: .small, isLoading: field.choicesState == .loading
        ) {
            Task { await field.loadChoices() }
        }
        .accessibilityLabel(SystemMessages.reloadChoicesLabel(field.setting.label))
        .accessibilityIdentifier("system.field.\(field.id).reload")
    }
}
