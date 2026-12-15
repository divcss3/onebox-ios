import OneBoxDesign
import SwiftUI

/// GroupFormFooterView 是一组设置底部的「恢复默认」「保存」，右对齐，对齐 Web `GroupFormFooter.vue`。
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
        VStack(spacing: 0) {
            Divider()
            HStack {
                Spacer(minLength: Spacing.sm)
                GlassGroup(spacing: Spacing.sm) {
                    // 玻璃容器自己不排版，两个按钮要放进栈里才会并排；辅助功能字号下并排放不下，就上下排。
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.sm) {
                            restoreButton
                            saveButton
                        }
                        VStack(alignment: .trailing, spacing: Spacing.sm) {
                            restoreButton
                            saveButton
                        }
                    }
                }
            }
            .padding(.top, Spacing.lg)
        }
    }

    @ViewBuilder
    private var restoreButton: some View {
        if showRestore {
            OneBoxButton(SystemMessages.restoreDefault, variant: .secondary, size: .small) {
                onRestore()
            }
            .disabled(disabled || !canRestore || saving)
            .accessibilityIdentifier("system.group.\(groupID).restore")
        }
    }

    private var saveButton: some View {
        OneBoxButton(SystemMessages.save, variant: .primary, size: .small, isLoading: saving) {
            onSave()
        }
        .disabled(disabled || !canSave || saving)
        .accessibilityIdentifier("system.group.\(groupID).save")
    }
}
