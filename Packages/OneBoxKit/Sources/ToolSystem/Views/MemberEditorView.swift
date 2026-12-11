import OneBoxDesign
import SwiftUI

/// MemberEditorView 是「添加成员」与「授权应用」的对话框：以弹层呈现，取消在左上、确认（添加或保存）在右上。
/// 添加时先写邮箱、再勾应用；改授权时标题下写着是谁，只勾应用。失败写在对话框里（添加时在邮箱框下），敲的字与勾原样留着。
struct MemberEditorView: View {
    let model: MemberEditorModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            PageScaffold {
                if let member = model.member {
                    Text(member.email)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .padding(.horizontal, Spacing.lg)
                        .accessibilityIdentifier("system.member.target")
                }
                if model.isAdding {
                    GroupedSection {
                        OneBoxTextField(
                            SystemMessages.emailLabel, text: $model.email, error: model.failure,
                            keyboard: .emailAddress, identifier: "system.member.email",
                            onSubmit: { submit() }
                        )
                        .padding(Spacing.lg)
                    }
                }
                appsSection
                if !model.isAdding, let failure = model.failure {
                    Text(failure)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .padding(.horizontal, Spacing.lg)
                        .accessibilityIdentifier("system.member.failure")
                }
            }
            .navigationTitle(model.title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(SystemMessages.cancel) { dismiss() }
                        .accessibilityIdentifier("system.member.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSaving {
                        ProgressView()
                            .accessibilityIdentifier("system.member.saving")
                    } else {
                        Button(model.submitTitle) { submit() }
                            .disabled(!model.canSubmit)
                            .accessibilityIdentifier("system.member.submit")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.member.editor")
    }

    private func submit() {
        Task {
            if await model.submit() { dismiss() }
        }
    }

    /// appsSection 是可以授权的应用：每个一行开关，对应 Web 的勾选框；服务器没有可授权的应用时写一句说明。
    @ViewBuilder private var appsSection: some View {
        GroupedSection(SystemMessages.appsLegend) {
            if model.apps.isEmpty {
                Text(SystemMessages.noAssignable)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("system.member.noApps")
            } else {
                ForEach(model.apps, id: \.id) { app in
                    GroupedToggleRow(
                        app.title,
                        isOn: Binding(
                            get: { model.isChosen(app.id) },
                            set: { model.setChosen(app.id, $0) })
                    )
                    .accessibilityIdentifier("system.member.app.\(app.id)")
                }
            }
        }
    }
}
