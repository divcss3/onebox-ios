import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundCardView 是一只基金的一行：图标、名字、定投与待确认的徽标，代码与净值日，以及市值、日收益、总收益三个数。
/// 排版对应 Web 的 `FundCard.vue` 收起时的样子。持仓列表里它是分组中的一行，整行是进详情页的入口，右边有箭头；
/// 详情页顶上是同一行（放在自己的分组里），没有箭头。
/// `idPrefix` 让两处各部分的无障碍标识不重名（列表 `fund.card`，详情 `fund.detail`）；
/// 列表里的行被链接按钮合成了一个元素，各部分的标识用不上，整行的标识与读法由链接自己给（见 `HoldingsSectionView`）。
/// 大字号下每一点宽度都要留给文字，箭头不画（整行照样是链接，读屏仍读作按钮）。
struct FundCardView: View {
    let fund: Fund
    var idPrefix = "fund.card"
    var showsChevron = true

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    titleRow
                    codeRow
                }
                figures
            }
            if showsChevron && !typeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var key: String { "\(idPrefix).\(fund.id)" }

    // MARK: 名字一行

    /// titleRow 是图标、名字与徽标：放得下排成一行，放不下徽标换到名字下面（图标跟着名字走，不会单独留在上一行）。
    private var titleRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                nameWithIcon
                badges
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                nameWithIcon
                badges
            }
        }
    }

    private var nameWithIcon: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            FundTypeIconView(name: fund.name)
            Text(FundPresentation.displayName(fund))
                .font(.headline)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("\(key).name")
        }
    }

    private var badges: some View {
        HStack(spacing: Spacing.sm) {
            if let dca = FundPresentation.dcaBadge(fund) {
                Chip(dca, tone: .accent)
                    .accessibilityIdentifier("\(key).dca")
            }
            if let pending = FundPresentation.pendingBadge(fund) {
                Chip(pending, tone: .warning)
                    .accessibilityIdentifier("\(key).pending")
            }
        }
    }

    // MARK: 代码与净值日

    /// codeRow 是「代码 · 净值日」和涨跌幅：放得下排一行，放不下涨跌幅换到下面，免得日期被拦腰折成两截。
    private var codeRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) {
                codeText
                changeText
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                codeText
                changeText
            }
        }
        .font(.subheadline.monospacedDigit())
    }

    /// 竖向按内容取高：窄屏加大字号时代码放不下一行，要折成两行而不是把后半截截成省略号。
    private var codeText: some View {
        Text(verbatim: FundPresentation.codeLine(fund))
            .foregroundStyle(.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("\(key).code")
    }

    @ViewBuilder
    private var changeText: some View {
        if let change = FundPresentation.changeText(fund) {
            Text(verbatim: change)
                .foregroundStyle(FundFormat.tone(fund.changePct ?? 0).style)
                .accessibilityIdentifier("\(key).change")
        }
    }

    // MARK: 三个数

    private var figures: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.sm) { figureColumns }
            VStack(alignment: .leading, spacing: Spacing.sm) { figureColumns }
        }
    }

    @ViewBuilder
    private var figureColumns: some View {
        figure(
            FundMessages.valueLabel, FundFormat.money(fund.value), tone: .neutral, part: "value")
        figure(
            FundMessages.dailyShort, FundFormat.money(fund.daily, sign: true), tone: FundFormat.tone(fund.daily),
            part: "daily")
        figure(
            FundMessages.totalShort, FundFormat.money(fund.totalReturn, sign: true),
            tone: FundFormat.tone(fund.totalReturn), part: "total")
    }

    private func figure(_ label: String, _ value: String, tone: FundTone, part: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            Text(verbatim: value)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(tone.style)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // 名称与数值读成一句：「日收益 +243.06」。
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(key).\(part)")
    }
}
