import OneBoxDesign
import SwiftUI

/// V2exCheckinView 显示签到状态那一行，以及失败时的原因与重试；未签到时带「签到」按钮。
struct V2exCheckinView: View {
    let model: V2exCheckinModel

    var body: some View {
        if let status = model.status {
            VStack(alignment: .leading, spacing: Spacing.md) {
                let summary = model.summary
                if !summary.isEmpty {
                    summaryRow(summary, status: status)
                }
                if status.state == .failed {
                    failureCard(status.message)
                }
            }
        }
    }

    private func summaryRow(_ summary: String, status: CheckinStatus) -> some View {
        GroupedSection {
            HStack(spacing: Spacing.md) {
                Image(systemName: "calendar")
                    .font(Typography.icon)
                    .foregroundStyle(Token.accent)
                    .accessibilityHidden(true)
                Text(summary)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("v2ex.checkin.summary")
                Spacer(minLength: Spacing.sm)
                if model.canCheckin {
                    OneBoxButton(V2exMessages.checkin, variant: .secondary, size: .small, isLoading: model.busy) {
                        Task { await model.manualCheckin() }
                    }
                    .accessibilityIdentifier("v2ex.checkin.button")
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.checkin")
    }

    private func failureCard(_ message: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.md) {
                failureText(message)
                Spacer(minLength: Spacing.sm)
                retryButton
            }
            VStack(alignment: .leading, spacing: Spacing.md) {
                failureText(message)
                retryButton
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Token.danger.opacity(0.1), in: .rect(cornerRadius: Radius.card))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.checkin.error")
    }

    private func failureText(_ message: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(Typography.icon)
                .foregroundStyle(Token.danger)
                .accessibilityHidden(true)
            Text(message)
                .font(Typography.rowDetail)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .accessibilityIdentifier("v2ex.checkin.error.message")
        }
    }

    private var retryButton: some View {
        OneBoxButton(V2exMessages.retry, variant: .secondary, size: .small, isLoading: model.busy) {
            Task { await model.manualCheckin() }
        }
        .accessibilityIdentifier("v2ex.checkin.retry")
    }
}
