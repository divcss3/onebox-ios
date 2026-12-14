import OneBoxCore
import OneBoxDesign
import SwiftUI

/// GroupBalanceBarView 是设置组顶部的余额条，对齐 Web `GroupBalance.vue`。
struct GroupBalanceBarView: View {
    let model: BalanceModel
    let groupID: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if model.isLoading, model.view == nil, model.failure == nil {
                Text(SystemMessages.balanceLoading)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.balance.\(groupID).loading")
            }
            if let failure = model.failure {
                Text(failure)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("system.balance.\(groupID).failure")
            }
            if let view = model.view {
                balanceContent(view)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.balance.\(groupID)")
    }

    @ViewBuilder
    private func balanceContent(_ view: BalancePayload) -> some View {
        if view.state != .failed, !view.items.isEmpty || !view.message.isEmpty {
            HStack(alignment: .center, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    primaryRow(view)
                    if !view.message.isEmpty, view.state != .failed {
                        Text(view.message)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("system.balance.\(groupID).message")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Spacing.sm) {
                    if !view.checkedAt.isEmpty {
                        Text(Format.dateTime(view.checkedAt))
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("system.balance.\(groupID).time")
                    }
                    OneBoxButton(
                        "", systemImage: "arrow.clockwise", variant: .plain, size: .small, isLoading: model.isLoading
                    ) {
                        Task { await model.refresh() }
                    }
                    .accessibilityLabel(SystemMessages.refreshBalanceLabel(model.title))
                    .accessibilityIdentifier("system.balance.\(groupID).refresh")
                }
            }
            .padding(Spacing.lg)
            .background(.canvas, in: .rect(cornerRadius: Radius.card))
        } else if view.state == .failed || (!view.items.isEmpty || !view.message.isEmpty) {
            Text(view.message)
                .font(Typography.rowDetail)
                .foregroundStyle(view.state == .failed ? Color.danger : Color.inkSoft)
                .accessibilityIdentifier("system.balance.\(groupID).message")
            if !view.checkedAt.isEmpty {
                HStack(spacing: Spacing.sm) {
                    Text(Format.dateTime(view.checkedAt))
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                    OneBoxButton(
                        "", systemImage: "arrow.clockwise", variant: .plain, size: .small, isLoading: model.isLoading
                    ) {
                        Task { await model.refresh() }
                    }
                    .accessibilityLabel(SystemMessages.refreshBalanceLabel(model.title))
                }
            }
        }
    }

    @ViewBuilder
    private func primaryRow(_ view: BalancePayload) -> some View {
        let primary = BalancePresentation.primaryValue(in: view.items)
        let secondary = BalancePresentation.secondaryText(groupID: groupID, items: view.items)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                if !primary.isEmpty {
                    Text(primary)
                        .font(Typography.display)
                        .foregroundStyle(.ink)
                        .accessibilityIdentifier("system.balance.\(groupID).item.\(primaryLabel(in: view.items))")
                }
                if !secondary.isEmpty {
                    Text(secondary)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if !primary.isEmpty {
                    Text(primary)
                        .font(Typography.display)
                        .foregroundStyle(.ink)
                }
                if !secondary.isEmpty {
                    Text(secondary)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
        }
    }

    private func primaryLabel(in items: [BalanceEntry]) -> String {
        items.first { $0.label == "总余额" || $0.label == "剩余额度" }?.label ?? items.first?.label ?? "总余额"
    }
}