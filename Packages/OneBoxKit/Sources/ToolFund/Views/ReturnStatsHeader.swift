import OneBoxDesign
import SwiftUI

/// ReturnStatsHeader 是收益卡两栏统计头：左栏大号盈亏与收益率胶囊，右栏盈/亏天数与比例横条。
struct ReturnStatsHeader: View {
    let periodTitle: String
    let periodReturn: Double
    let winDays: Int
    let lossDays: Int
    let returnRate: String?

    private var tone: FundTone { FundFormat.tone(periodReturn) }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            leftColumn
            Spacer(minLength: Spacing.sm)
            rightColumn
        }
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(periodTitle)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: FundFormat.money(periodReturn, sign: true))
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(tone.style)
                if let returnRate {
                    Text(verbatim: returnRate)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(tone.style)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, 2)
                        .background(tone.style.opacity(0.12), in: .capsule)
                        .accessibilityLabel(FundReturnMessages.rateCapsuleAccessibility(returnRate))
                        .accessibilityIdentifier("fund.returns.rateCapsule")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(periodTitle) \(FundFormat.money(periodReturn, sign: true))")
        .accessibilityIdentifier("fund.returns.periodReturn")
    }

    private var rightColumn: some View {
        let bars = FundReturnPresentation.winLossBarWidths(win: winDays, loss: lossDays)
        return VStack(alignment: .trailing, spacing: Spacing.xs) {
            Text(FundReturnMessages.winLoss)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            HStack(spacing: 0) {
                Text(verbatim: "\(winDays)")
                    .foregroundStyle(Token.rise)
                Text(verbatim: " / ")
                    .foregroundStyle(.inkSoft)
                Text(verbatim: "\(lossDays)")
                    .foregroundStyle(Token.fall)
            }
            .font(.body.weight(.semibold).monospacedDigit())
            HStack(spacing: 2) {
                if bars.win > 0 {
                    Capsule().fill(Token.rise).frame(width: bars.win, height: 4)
                }
                if bars.loss > 0 {
                    Capsule().fill(Token.fall).frame(width: bars.loss, height: 4)
                }
            }
            .frame(width: FundReturnPresentation.winLossBarTotalWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(FundReturnMessages.winLoss) \(FundReturnMessages.winLossText(win: winDays, loss: lossDays))"
        )
        .accessibilityIdentifier("fund.returns.winLoss")
    }
}
