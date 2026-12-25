import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundFormShell 是基金各个表单弹层共用的外壳：标题、取消在左上、提交在右上（提交中换成转圈）、
/// 一张放输入框的卡片、卡片底部的失败提示。取消与关闭手势在提交途中是关着的，免得请求发出去了界面却没了。
/// 出错时按 `form.attention` 滚到出错的输入框：大字号下表单比屏幕长，错误写在看不见的位置等于没写。
struct FundFormShell<Model: FundSubmittable, Content: View>: View {
    let identifier: String
    let title: String
    let submitTitle: String
    let model: Model
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var form: FormState { model.form }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    OneBoxCard {
                        VStack(alignment: .leading, spacing: Spacing.lg) {
                            content
                            if let failure = form.failure {
                                InlineAlert(message: failure)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("\(identifier).failure")
                                    .id(FundFormPlace.failure)
                            }
                        }
                    }
                    .padding(Spacing.lg)
                }
                .onChange(of: form.attention) { _, beacon in
                    guard let beacon else { return }
                    withAnimation(reduceMotion ? nil : Motion.standard()) {
                        proxy.scrollTo(beacon.place, anchor: .center)
                    }
                }
            }
            .background(Token.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FundManageMessages.cancel) { dismiss() }
                        .disabled(form.isSaving)
                        .accessibilityIdentifier("\(identifier).cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if form.isSaving {
                        ProgressView()
                            .accessibilityIdentifier("\(identifier).saving")
                    } else {
                        Button(submitTitle) { submit() }
                            .accessibilityIdentifier("\(identifier).submit")
                    }
                }
            }
        }
        .interactiveDismissDisabled(form.isSaving)
        // 校验没过给一下警告、提交失败给一下失败的触觉：滚到出错的输入框时人不一定看着那里。
        .haptic(trigger: form.attention) { _, new in
            guard let new else { return nil }
            return new.place == .failure ? .error : .warning
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func submit() {
        Task {
            if await model.submit() { dismiss() }
        }
    }
}

/// FormNote 是表单卡片顶上的一句说明（Web 对话框的 `description`）。
struct FormNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Typography.rowTitle)
            .foregroundStyle(.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
