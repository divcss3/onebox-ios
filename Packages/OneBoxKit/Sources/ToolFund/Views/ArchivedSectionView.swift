import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ArchivedSectionView 是页面底部折叠的「已归档」：清仓与「删除」都是归档，收益历史保留、曲线不断崖。
/// 每一项可以「恢复」，或者「彻底删除」（连历史与快照一起没，累计收益曲线永久改变）；彻底删除先弹确认框。
/// 默认收起，对应 Web 的 `AppleCollapse`；收起状态不记住，每次进页面都是收起的。展开后是一个分组，每个归档的基金一行。
struct ArchivedSectionView: View {
    let items: [ArchivedFund]
    let actions: FundActionsModel

    @State private var pendingRemove: ArchivedFund?

    var body: some View {
        DisclosureSection(identifier: "fund.archived", headerInset: Spacing.lg) { _ in
            GroupedHeader(FundManageMessages.archivedTitle)
        } content: {
            GroupedSection {
                ForEach(items) { item in
                    row(item)
                }
            }
        }
        .alert(
            pendingRemove.map { FundManageMessages.removeTitle(FundManagePresentation.archivedName($0)) }
                ?? FundManageMessages.remove,
            isPresented: confirmingRemove, presenting: pendingRemove
        ) { item in
            Button(FundManageMessages.cancel, role: .cancel) {}
            Button(FundManageMessages.confirmRemove, role: .destructive) {
                Task { await actions.remove(item) }
            }
        } message: { _ in
            Text(FundManageMessages.removeWarning)
        }
        // 弹出的是「这一步不能反悔」的确认，给一下警告触觉；取消时不给。
        .haptic(trigger: pendingRemove?.id) { _, new in new == nil ? nil : .warning }
    }

    private var confirmingRemove: Binding<Bool> {
        Binding(get: { pendingRemove != nil }, set: { if !$0 { pendingRemove = nil } })
    }

    private func row(_ item: ArchivedFund) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(FundManagePresentation.archivedName(item))
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .accessibilityIdentifier("fund.archived.\(item.id).name")
            // 文字部分与有颜色的金额：一行放得下就排一行，放不下（大字号）金额换到下一行，不把「已实现收益」拦腰折断。
            // 读屏时合成一句话（分隔由 `archivedSummary` 自己写）。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    lineText(item)
                    realizedText(item)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    lineText(item)
                    realizedText(item)
                }
            }
            .font(Typography.rowDetail.monospacedDigit())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(FundManagePresentation.archivedSummary(item))
            .accessibilityIdentifier("fund.archived.\(item.id).line")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) { buttons(item) }
                VStack(alignment: .leading, spacing: Spacing.sm) { buttons(item) }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.archived.\(item.id)")
    }

    private func lineText(_ item: ArchivedFund) -> some View {
        Text(verbatim: FundManagePresentation.archivedLine(item))
            .foregroundStyle(.inkSoft)
    }

    private func realizedText(_ item: ArchivedFund) -> some View {
        Text(verbatim: FundManagePresentation.archivedRealized(item))
            .foregroundStyle(FundFormat.tone(item.realized).style)
    }

    @ViewBuilder
    private func buttons(_ item: ArchivedFund) -> some View {
        OneBoxButton(FundManageMessages.restore, variant: .secondary, size: .small) {
            Task { await actions.restore(item) }
        }
        .disabled(actions.isBusy)
        .accessibilityIdentifier("fund.archived.restore.\(item.id)")
        OneBoxButton(FundManageMessages.remove, variant: .danger, size: .small) {
            pendingRemove = item
        }
        .disabled(actions.isBusy)
        .accessibilityIdentifier("fund.archived.remove.\(item.id)")
    }
}
