import OneBoxCore
import OneBoxDesign
import SwiftUI

/// SummaryCardView 是页面顶上的汇总卡：总市值、当日收益与累计收益、净值日，以及两条提醒。
/// 读取的各种状态都在卡片里（与 Web 一致）：加载中是骨架、失败带「重试」、一只基金都没有时是带「添加基金」按钮的空状态。
struct SummaryCardView: View {
    let model: FundsViewModel
    /// onAdd 是空状态里的「添加基金」：与导航栏里的加号打开同一个弹层。
    let onAdd: @MainActor () -> Void

    var body: some View {
        OneBoxCard {
            LoadStateView(
                model.state, failureTitle: FundMessages.loadFailureTitle, isEmpty: { $0.isEmpty },
                refreshFailed: model.refreshFailed, retry: { Task { await model.refresh() } }
            ) {
                EmptyState(
                    systemImage: "chart.line.uptrend.xyaxis", title: FundMessages.empty,
                    actionTitle: FundManageMessages.addFund, action: onAdd)
            } content: { payload in
                SummaryContentView(payload: payload)
            }
        }
    }
}

private struct SummaryContentView: View {
    let payload: FundsPayload

    private var summary: FundSummary { payload.summary }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if let note = FundPresentation.historyOnlyNote(payload) {
                Text(note)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("fund.historyOnly")
            }
            Text(verbatim: FundPresentation.totalValue(summary))
                .font(Typography.display)
                .foregroundStyle(.ink)
                // 大字号下一整串金额不该折成两行：折了读不出是一个数。
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityIdentifier("fund.summary.value")
            // 放不下并排就上下排，两行各占一行。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.xl) {
                    dailyLine
                    totalLine
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    dailyLine
                    totalLine
                }
            }
            .font(Typography.rowTitle.monospacedDigit())
            if let line = FundPresentation.navDateLine(summary) {
                Text(verbatim: line)
                    .font(Typography.rowTitle.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("fund.summary.navDate")
            }
            if payload.nav.behind {
                Text(FundMessages.navBehind)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("fund.summary.behind")
            }
            if payload.calendarDegraded {
                Text(FundMessages.calendarDegraded)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("fund.summary.degraded")
            }
        }
    }

    private var dailyLine: some View {
        Text(verbatim: FundPresentation.dailyLine(summary))
            .foregroundStyle(FundFormat.tone(summary.daily).style)
            .accessibilityIdentifier("fund.summary.daily")
    }

    private var totalLine: some View {
        Text(verbatim: FundPresentation.totalLine(summary))
            .foregroundStyle(FundFormat.tone(summary.totalReturn).style)
            .accessibilityIdentifier("fund.summary.total")
    }
}
