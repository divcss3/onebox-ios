import OneBoxDesign
import SwiftUI

/// AgentRenameSheet 是「重命名会话」弹层：一个输入框，从现在的名字开始。保存失败的原话写在输入框下面
/// （弹层盖住了页面上的提示），输入的内容留着，改一改还能再存。
struct AgentRenameSheet: View {
    @Bindable var model: AgentRenameModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                OneBoxCard {
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        OneBoxTextField(
                            AgentMessages.renameLabel, text: $model.draft, autocapitalization: .sentences,
                            submitLabel: .done, maxLength: AgentRenameModel.maxLength, identifier: "agent.rename.name",
                            onSubmit: { save() })
                        if let failure = model.failure {
                            InlineAlert(message: failure)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("agent.rename.failure")
                        }
                    }
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(AgentMessages.renameTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AgentMessages.cancel) { dismiss() }
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("agent.rename.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSaving {
                        ProgressView()
                            .accessibilityIdentifier("agent.rename.saving")
                    } else {
                        Button(AgentMessages.save) { save() }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("agent.rename.submit")
                    }
                }
            }
        }
        .sheetDetents([.medium])
        .interactiveDismissDisabled(model.isSaving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.rename")
    }

    private func save() {
        Task {
            if await model.save() { dismiss() }
        }
    }
}
