import OneBoxDesign
import SwiftUI

/// ReturnStatsHeader 是收益卡两栏统计头：左栏大号盈亏与收益率胶囊，右栏盈/亏天数与比例横条。
/// 金额不折行：并排放不下收益率胶囊时，胶囊挪到金额下面；两栏并排还放不下（辅助功能字号）就上下排，金额最后才缩小。
/// 右栏的宽度只由文字决定，横条盖在它的底边、与文字一样长，不再为横条预留一块固定的宽度，金额能用的地方因此更宽。
struct ReturnStatsHeader: View {
    let periodTitle: String
    let periodReturn: Double
    let winDays: Int
    let lossDays: Int
    let returnRate: String?

    private var tone: FundTone { FundFormat.tone(periodReturn) }

    var body: some View {
        // 三种排法按顺序试，用第一种放得下的：胶囊在金额旁、胶囊在金额下、两栏上下排。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) {
                leftColumn(rateBesideAmount: true)
                Spacer(minLength: Spacing.sm)
                rightColumn(alignment: .trailing)
            }
            HStack(alignment: .top, spacing: Spacing.md) {
                leftColumn(rateBesideAmount: false)
                Spacer(minLength: Spacing.sm)
                rightColumn(alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: Spacing.md) {
                leftColumn(rateBesideAmount: false)
                rightColumn(alignment: .leading)
            }
        }
    }

    private func leftColumn(rateBesideAmount: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(periodTitle)
                .font(Typography.rowTitle)
                .foregroundStyle(.inkSoft)
            if rateBesideAmount {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    amount
                    rateCapsule
                }
            } else {
                amount
                rateCapsule
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(periodTitle) \(FundFormat.money(periodReturn, sign: true))")
        .accessibilityIdentifier("fund.returns.periodReturn")
    }

    /// amount 是大号的区间盈亏；一行写完，所有排法都放不下时才整体缩小。
    private var amount: some View {
        Text(verbatim: FundFormat.money(periodReturn, sign: true))
            .font(Typography.figure)
            .foregroundStyle(tone.style)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityIdentifier("fund.returns.amount")
    }

    @ViewBuilder private var rateCapsule: some View {
        if let returnRate {
            Text(verbatim: returnRate)
                .font(Typography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(tone.style)
                .lineLimit(1)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, 2)
                .background(tone.style.opacity(0.12), in: .capsule)
                .accessibilityLabel(FundReturnMessages.rateCapsuleAccessibility(returnRate))
                .accessibilityIdentifier("fund.returns.rateCapsule")
        }
    }

    private func rightColumn(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: Spacing.xs) {
            Text(FundReturnMessages.winLoss)
                .font(Typography.rowTitle)
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
            HStack(spacing: 0) {
                Text(verbatim: "\(winDays)")
                    .foregroundStyle(Token.rise)
                Text(verbatim: " / ")
                    .foregroundStyle(.inkSoft)
                Text(verbatim: "\(lossDays)")
                    .foregroundStyle(Token.fall)
            }
            .font(Typography.rowTitle.weight(.medium).monospacedDigit())
            .lineLimit(1)
        }
        // 先给横条留出位置，再把它盖在这一栏的底边：盖层不占布局，这一栏的宽仍由两行文字里更宽的那行定，横条也就跟着一样长。
        .padding(.bottom, Spacing.xs + WinLossBar.height)
        .overlay(alignment: .bottom) {
            WinLossBar(win: winDays, loss: lossDays)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(FundReturnMessages.winLoss) \(FundReturnMessages.winLossText(win: winDays, loss: lossDays))"
        )
        .accessibilityIdentifier("fund.returns.winLoss")
    }
}

/// WinLossBar 是盈、亏天数的比例横条：宽度取它盖着的那一栏的宽，涨红跌绿，只是装饰（数字已经写在上面）。
private struct WinLossBar: View {
    static let height = 4.0

    let win: Int
    let loss: Int

    var body: some View {
        GeometryReader { proxy in
            let widths = FundReturnPresentation.winLossBarWidths(win: win, loss: loss, total: proxy.size.width)
            HStack(spacing: FundReturnPresentation.winLossBarGap) {
                if widths.win > 0 {
                    Capsule().fill(Token.rise).frame(width: widths.win)
                }
                if widths.loss > 0 {
                    Capsule().fill(Token.fall).frame(width: widths.loss)
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }
}
