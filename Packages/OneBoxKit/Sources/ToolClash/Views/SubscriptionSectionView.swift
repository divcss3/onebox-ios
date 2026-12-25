import OneBoxDesign
import SwiftUI

/// SubscriptionSectionView 是订阅这一块：节点数与更新时间一段一行地排，失败原因、设置警告与「没接入」的说明，
/// 以及整行可点的「更新订阅」。没有订阅源时整块不出现（由调用方判断）。
/// Web 把这些字挤在「代理组」标题旁边并用不换行的小技巧；手机上单独成块，一段一行，「自动更新」这样的词不会被拦腰折断。
struct SubscriptionSectionView: View {
    let model: ClashViewModel
    let state: ClashState

    private var parts: [String] { ClashFormat.subscriptionParts(state.subscriptionLine) }

    var body: some View {
        GroupedSection(ClashMessages.subscriptionTitle) {
            if !parts.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        Text(part)
                    }
                }
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                // 几段合成一句读：旁白不必一段一停。
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("clash.subscription.line")
            }
            if !state.subscription.error.isEmpty {
                errorRow(state.subscription.error)
            }
            if !state.subscription.warning.isEmpty {
                StaleNote(
                    state.subscription.warning, systemImage: "exclamationmark.triangle",
                    identifier: "clash.subscription.warning"
                )
                .padding(Spacing.lg)
            }
            if state.subscriptionMissing {
                StaleNote(
                    ClashMessages.subscriptionMissing, systemImage: "exclamationmark.triangle",
                    identifier: "clash.subscription.missing"
                )
                .padding(Spacing.lg)
            }
            if state.subscription.provider {
                GroupedButtonRow(
                    ClashMessages.refreshSubscription, systemImage: "arrow.clockwise",
                    isLoading: model.isRefreshingSubscription
                ) {
                    Task { await model.refreshSubscription() }
                }
                .disabled(model.isLocked)
                .accessibilityIdentifier("clash.subscription.refresh")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clash.subscription")
    }

    /// errorRow 是上一次拉取失败的原因：红色的图标加原话；颜色之外有图标与文字，不只靠颜色。
    private func errorRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Image(systemName: "xmark.octagon.fill")
                .font(Typography.icon)
                .foregroundStyle(.danger)
                .accessibilityHidden(true)
            Text(text)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .multilineTextAlignment(.leading)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("clash.subscription.error")
    }
}
