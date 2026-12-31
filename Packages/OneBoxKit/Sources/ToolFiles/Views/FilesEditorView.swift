import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FilesEditorView 是在线编辑文本的弹层：读出服务器上的内容，在文本框里改，保存后覆盖原文件。
struct FilesEditorView: View {
    @Bindable var model: FilesEditorModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch model.loadState {
                case .loading:
                    LoadingPlaceholder(rows: 6)
                        .padding(.horizontal, Spacing.lg)
                        .padding(.top, Spacing.sm)
                case .failed(let message):
                    InlineAlert(title: FilesMessages.editLoadFailureTitle, message: message) {
                        Task { await model.load() }
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.sm)
                case .loaded:
                    editor
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.canvas)
            .navigationTitle(FilesMessages.editTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FilesMessages.cancel) { dismiss() }
                        .disabled(model.saving)
                        .accessibilityIdentifier("files.editor.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.saving {
                        ProgressView()
                            .accessibilityIdentifier("files.editor.saving")
                    } else {
                        Button(FilesMessages.save) {
                            Task {
                                if await model.save() { dismiss() }
                            }
                        }
                        .disabled(!model.canSave)
                        .accessibilityIdentifier("files.editor.save")
                    }
                }
            }
            .task { await model.load() }
        }
        .interactiveDismissDisabled(model.saving)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("files.editor")
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            TextEditor(text: $model.draft)
                .font(Typography.rowTitle.monospaced())
                .foregroundStyle(.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .scrollContentBackground(.hidden)
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.surface, in: .rect(cornerRadius: Radius.card))
                .disabled(model.saving)
                .accessibilityLabel(FilesMessages.editContentLabel)
                .accessibilityIdentifier("files.editor.text")
            if let message = model.validationMessage {
                Text(message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("files.editor.error")
            } else {
                Text(FilesMessages.editHint)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("files.editor.hint")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.lg)
    }
}
