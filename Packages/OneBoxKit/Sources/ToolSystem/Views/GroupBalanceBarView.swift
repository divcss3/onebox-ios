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
            // 金额、明细与时间并排放不下（手机竖屏、辅助功能字号）就把时间与刷新挪到下一行，免得被挤得一字一行。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Spacing.md) {
                    amountBlock(view)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    checkedRow(view)
                }
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    amountBlock(view)
                    checkedRow(view)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.lg)
            .background(.canvas, in: .rect(cornerRadius: Radius.card))
        } else if view.state == .failed || (!view.items.isEmpty || !view.message.isEmpty) {
            Text(view.message)
                .font(Typography.rowDetail)
                .foregroundStyle(view.state == .failed ? Color.danger : Color.inkSoft)
                .accessibilityIdentifier("system.balance.\(groupID).message")
            if !view.checkedAt.isEmpty {
                checkedRow(view)
            }
        }
    }

    private func amountBlock(_ view: BalancePayload) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            primaryRow(view)
            if !view.message.isEmpty, view.state != .failed {
                Text(view.message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("system.balance.\(groupID).message")
            }
        }
    }

    private func checkedRow(_ view: BalancePayload) -> some View {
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

    @ViewBuilder
    private func primaryRow(_ view: BalancePayload) -> some View {
        let primary = BalancePresentation.primaryValue(in: view.items)
        let segments = BalancePresentation.secondarySegments(groupID: groupID, items: view.items)
        // 标识符两种排法都要有：手机上并排放不下，ViewThatFits 选的就是下面那种。
        let primaryID = "system.balance.\(groupID).item.\(primaryLabel(in: view.items))"
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                primaryText(primary, id: primaryID)
                secondaryLines(segments)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                primaryText(primary, id: primaryID)
                secondaryLines(segments)
            }
        }
    }

    @ViewBuilder
    private func primaryText(_ primary: String, id: String) -> some View {
        if !primary.isEmpty {
            Text(primary)
                .font(Typography.display)
                .foregroundStyle(.ink)
                .accessibilityIdentifier(id)
        }
    }

    /// secondaryLines 把明细排成一行；一行放不下就一段一行，免得把「赠送」这样的词拆在两行。
    @ViewBuilder
    private func secondaryLines(_ segments: [String]) -> some View {
        if !segments.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text(segments.joined(separator: "\u{3000}"))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        Text(segment)
                    }
                }
            }
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
        }
    }

    private func primaryLabel(in items: [BalanceEntry]) -> String {
        items.first { $0.label == "总余额" || $0.label == "剩余额度" }?.label ?? items.first?.label ?? "总余额"
    }
}
