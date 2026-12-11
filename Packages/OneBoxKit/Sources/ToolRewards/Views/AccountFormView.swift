import OneBoxDesign
import SwiftUI

/// AccountFormView 是「添加账号」与「编辑账号」的表单：以弹层呈现，取消在左上、保存在右上。
/// 失败写在表单里，敲的字原样留着；密码类三项要先读出来才能改，读不到时那几个框关着并写明原因。
struct AccountFormView: View {
    let model: AccountFormModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    OneBoxCard {
                        VStack(alignment: .leading, spacing: Spacing.lg) {
                            basics(model)
                            advanced(model)
                            if let failure = model.failure {
                                alert(failure, identifier: "rewards.form.failure")
                                    .id(AccountFormModel.Place.failure)
                            }
                        }
                    }
                    .padding(Spacing.lg)
                }
                .scrollDismissesKeyboard(.interactively)
                // 表单比屏幕长、键盘一升起更短，错误写在看不见的地方等于没写：出错就滚到那里。
                .onChange(of: model.attention) { _, beacon in
                    guard let beacon else { return }
                    withAnimation(reduceMotion ? nil : Motion.standard()) {
                        proxy.scrollTo(beacon.place, anchor: .center)
                    }
                }
            }
            .background(Token.canvas)
            .navigationTitle(model.title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(RewardsMessages.cancel) { dismiss() }
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("rewards.form.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSaving {
                        ProgressView()
                            .accessibilityIdentifier("rewards.form.saving")
                    } else {
                        Button(RewardsMessages.save) { submit() }
                            .accessibilityIdentifier("rewards.form.submit")
                    }
                }
            }
        }
        // 保存途中不能下拉关掉：请求已经发出，关了就看不到结果。
        .interactiveDismissDisabled(model.isSaving)
        // 校验没过给一下警告、提交失败给一下失败的触觉：滚到出错的输入框时人不一定看着那里。
        .haptic(trigger: model.attention) { _, new in
            guard let new else { return nil }
            return new.place == .failure ? .error : .warning
        }
        .task { await model.loadSecrets() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.accountForm")
    }

    private func submit() {
        Task {
            if await model.submit() { dismiss() }
        }
    }

    // MARK: 基本信息

    @ViewBuilder
    private func basics(_ model: AccountFormModel) -> some View {
        @Bindable var model = model
        OneBoxTextField(
            RewardsMessages.emailLabel, text: $model.email, error: model.emailError, keyboard: .emailAddress,
            maxLength: 254, identifier: "rewards.form.email"
        )
        .id(AccountFormModel.Place.email)
        if let note = model.secretsFailure {
            alert(note, identifier: "rewards.form.secretsFailure")
        }
        OneBoxTextField(
            RewardsMessages.passwordLabel, text: $model.password, placeholder: model.secretsPlaceholder,
            hint: RewardsMessages.passwordHint, maxLength: 256, identifier: "rewards.form.password"
        )
        .disabled(model.secretsShut)
        OneBoxTextField(
            RewardsMessages.totpLabel, text: $model.totp, placeholder: model.secretsPlaceholder,
            hint: RewardsMessages.totpHint, identifier: "rewards.form.totp"
        )
        .disabled(model.secretsShut)
        OneBoxTextField(
            RewardsMessages.recoveryLabel, text: $model.recovery, hint: RewardsMessages.recoveryHint,
            keyboard: .emailAddress, maxLength: 254, identifier: "rewards.form.recovery")
    }

    // MARK: 高级设置

    private func advanced(_ model: AccountFormModel) -> some View {
        @Bindable var model = model
        return DisclosureSection(identifier: "rewards.form.advanced", isExpanded: $model.advancedOpen) { _ in
            Text(RewardsMessages.advancedTitle)
                .font(Typography.rowDetail.weight(.medium))
                .foregroundStyle(.ink)
        } content: {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text(RewardsMessages.advancedNote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                OneBoxTextField(
                    RewardsMessages.geoLabel, text: $model.geo, hint: RewardsMessages.geoHint, maxLength: 4,
                    identifier: "rewards.form.geo")
                OneBoxTextField(
                    RewardsMessages.langLabel, text: $model.lang, hint: RewardsMessages.langHint, maxLength: 12,
                    identifier: "rewards.form.lang")
                OneBoxTextField(
                    RewardsMessages.proxyUrlLabel, text: $model.proxyURL,
                    placeholder: RewardsMessages.proxyUrlPlaceholder, hint: RewardsMessages.proxyUrlHint,
                    keyboard: .URL, maxLength: 255, identifier: "rewards.form.proxyUrl")
                OneBoxTextField(
                    RewardsMessages.proxyPortLabel, text: $model.proxyPort, error: model.portError,
                    keyboard: .numberPad, maxLength: 5, identifier: "rewards.form.proxyPort"
                )
                .id(AccountFormModel.Place.port)
                OneBoxTextField(
                    RewardsMessages.proxyUserLabel, text: $model.proxyUser, maxLength: 255,
                    identifier: "rewards.form.proxyUser")
                OneBoxTextField(
                    RewardsMessages.proxyPasswordLabel, text: $model.proxyPassword,
                    placeholder: model.secretsPlaceholder, maxLength: 256, identifier: "rewards.form.proxyPassword"
                )
                .disabled(model.secretsShut)
            }
        }
    }

    // MARK: 提示块

    /// alert 是表单里的一块红边提示，对应 Web 表单里 `role="alert"` 的那一块；外面包一层只是为了给它一个界面测试找得到的标识。
    private func alert(_ text: String, identifier: String) -> some View {
        InlineAlert(message: text)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
    }
}
