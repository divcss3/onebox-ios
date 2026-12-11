import OneBoxDesign
import SwiftUI

/// ProfileSheet 是「举报人资料」弹层：提交举报时以这个人的名义，内容直接显示。
/// 取消在左上、保存在右上；改完才能点保存，只存改过的项，把某一项清空再保存就是清除它。
/// 失败写在弹层里（弹层盖住了页面上的提示），填的内容原样留着。
struct ProfileSheet: View {
    let model: ProfileModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let failureAnchor = "failure"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                PageScaffold(spacing: Spacing.lg) {
                    Text(WeizhangMessages.profileDescription)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .padding(.horizontal, Spacing.lg)
                    // 失败放在表单上面：下面的字段有七项，写在最底下的话手机上要滚下去才看得见。
                    if let failure = model.failure {
                        Text(failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .padding(.horizontal, Spacing.lg)
                            .id(Self.failureAnchor)
                            .accessibilityIdentifier("weizhang.profile.failure")
                    }
                    content
                }
                .onChange(of: model.failure) { _, failure in
                    guard failure != nil else { return }
                    withAnimation(reduceMotion ? nil : Motion.snappy) {
                        proxy.scrollTo(Self.failureAnchor, anchor: .top)
                    }
                }
            }
            .navigationTitle(WeizhangMessages.profileTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .disabled(model.saving)
                        .accessibilityIdentifier("weizhang.profile.close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.saving {
                        ProgressView()
                            .accessibilityIdentifier("weizhang.profile.saving")
                    } else {
                        Button(WeizhangMessages.save) { save() }
                            .disabled(!model.canSave)
                            .accessibilityIdentifier("weizhang.profile.save")
                    }
                }
            }
        }
        // 保存途中不能下拉关掉：请求已经发出，关了就看不到结果。
        .interactiveDismissDisabled(model.saving)
        .task { await model.load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.profile")
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            GroupedSection {
                LoadingPlaceholder(rows: 5)
                    .padding(Spacing.lg)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("weizhang.profile.loading")
        case .failed(let message):
            InlineAlert(message: message) {
                Task { await model.load() }
            }
        case .loaded:
            fields
                .disabled(model.saving)
        }
    }

    @ViewBuilder
    private var fields: some View {
        GroupedSection {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                ForEach(model.required) { field in
                    OneBoxTextField(
                        field.label, text: draft(of: field),
                        identifier: "weizhang.profile.field.\(field.key)")
                }
            }
            .padding(Spacing.lg)
        }
        if !model.optional.isEmpty {
            GroupedSection(WeizhangMessages.profileOptionalTitle, footer: WeizhangMessages.profileOptionalNote) {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(model.optional) { field in
                        OneBoxTextField(
                            field.label, text: draft(of: field),
                            identifier: "weizhang.profile.field.\(field.key)")
                    }
                }
                .padding(Spacing.lg)
            }
        }
    }

    /// draft 是一项资料的输入框绑定：字典的「带默认值」下标是自动闭包，不能写进键路径，所以自己造。
    private func draft(of field: WeizhangProfileField) -> Binding<String> {
        Binding(
            get: { model.drafts[field.key] ?? "" },
            set: { model.drafts[field.key] = $0 })
    }

    private func save() {
        Task {
            if await model.save() { dismiss() }
        }
    }
}
