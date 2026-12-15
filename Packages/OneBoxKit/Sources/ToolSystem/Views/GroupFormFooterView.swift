import OneBoxDesign
import SwiftUI

/// GroupFormFooterView 是一组设置底部的「恢复默认」「保存」，对齐 Web `GroupFormFooter.vue`：
/// 两个按钮各占一半宽、排在卡片下面，保存在右；没有可恢复的默认值时只有一个满宽的「保存」。
struct GroupFormFooterView: View {
    let groupID: String
    let showRestore: Bool
    let canRestore: Bool
    let canSave: Bool
    let saving: Bool
    let disabled: Bool
    let onRestore: () -> Void
    let onSave: () -> Void

    var body: some View {
        GlassGroup(spacing: Spacing.sm) {
            // 玻璃容器自己不排版，两个按钮要放进栈里才会并排；辅助功能字号下并排放不下，就上下排。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) {
                    restoreButton
                    saveButton
                }
                VStack(spacing: Spacing.sm) {
                    restoreButton
                    saveButton
                }
            }
        }
    }

    @ViewBuilder
    private var restoreButton: some View {
        if showRestore {
            OneBoxButton(SystemMessages.restoreDefault, variant: .secondary, fullWidth: true) {
                onRestore()
            }
            .disabled(disabled || !canRestore || saving)
            .accessibilityIdentifier("system.group.\(groupID).restore")
        }
    }

    private var saveButton: some View {
        OneBoxButton(SystemMessages.save, variant: .primary, isLoading: saving, fullWidth: true) {
            onSave()
        }
        .disabled(disabled || !canSave || saving)
        .accessibilityIdentifier("system.group.\(groupID).save")
    }
}
