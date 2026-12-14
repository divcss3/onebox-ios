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
                    if showRestore {
                        OneBoxButton(
                            SystemMessages.restoreDefault, variant: .secondary, size: .small
                        ) {
                            onRestore()
                        }
                        .disabled(disabled || !canRestore || saving)
                        .accessibilityIdentifier("system.group.\(groupID).restore")
                    }
                    OneBoxButton(
                        SystemMessages.save, variant: .primary, size: .small, isLoading: saving
                    ) {
                        onSave()
                    }
                    .disabled(disabled || !canSave || saving)
                    .accessibilityIdentifier("system.group.\(groupID).save")
                }
            }
            .padding(.top, Spacing.lg)
        }
    }
}