import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundCardView 是一只基金的一行：图标、名字，右上角是带涨跌色的日涨跌幅胶囊；第二行是代码与净值日、
/// 定投与待确认的徽标；下面是市值、日收益、总收益三个数（后两列靠右）。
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

    /// titleRow 是图标、名字与右边的日涨跌幅胶囊；普通字号下胶囊留在右上角，
    /// 辅助功能字号下放到名字下面，名字不被挤成一两个字一行。
    @ViewBuilder private var titleRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                nameWithIcon
                changeBadge
            }
        } else {
            HStack(alignment: .center, spacing: Spacing.sm) {
                nameWithIcon
                Spacer(minLength: Spacing.xs)
                changeBadge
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

    @ViewBuilder private var changeBadge: some View {
        if let change = FundPresentation.changeText(fund) {
            Text(verbatim: change)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(changeTone.style)
                .lineLimit(1)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, 2)
                .background(changeBackground, in: .capsule)
                .fixedSize()
                .accessibilityIdentifier("\(key).change")
        }
    }

    private var changeTone: FundTone { FundFormat.tone(fund.changePct ?? 0) }

    private var changeBackground: Color {
        switch changeTone {
        case .rise, .fall: changeTone.style.opacity(0.12)
        case .neutral: Token.shade.opacity(0.08)
        }
    }

    // MARK: 代码、净值日与徽标

    /// codeRow 是「代码 · 净值日」与定投、待确认的徽标：放得下一行排完，放不下徽标换到下一行，免得日期被拦腰折成两截。
    private var codeRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                codeText
                badges
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                codeText
                badges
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

    private var dcaBadge: String? { FundPresentation.dcaBadge(fund) }
    private var pendingBadge: String? { FundPresentation.pendingBadge(fund) }

    @ViewBuilder private var badges: some View {
        if dcaBadge != nil || pendingBadge != nil {
            HStack(spacing: Spacing.sm) {
                if let dca = dcaBadge {
                    Chip(dca, tone: .accent)
                        .accessibilityIdentifier("\(key).dca")
                }
                if let pending = pendingBadge {
                    Chip(pending, tone: .warning)
                        .accessibilityIdentifier("\(key).pending")
                }
            }
        }
    }

    // MARK: 三个数

    private var figures: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.sm) {
                figure(
                    FundMessages.valueLabel, FundFormat.money(fund.value), tone: .neutral, part: "value",
                    alignment: .leading)
                figure(
                    FundMessages.dailyShort, FundFormat.money(fund.daily, sign: true),
                    tone: FundFormat.tone(fund.daily),
                    part: "daily", alignment: .trailing)
                figure(
                    FundMessages.totalShort, FundFormat.money(fund.totalReturn, sign: true),
                    tone: FundFormat.tone(fund.totalReturn), part: "total", alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                figure(
                    FundMessages.valueLabel, FundFormat.money(fund.value), tone: .neutral, part: "value",
                    alignment: .leading)
                figure(
                    FundMessages.dailyShort, FundFormat.money(fund.daily, sign: true),
                    tone: FundFormat.tone(fund.daily),
                    part: "daily", alignment: .leading)
                figure(
                    FundMessages.totalShort, FundFormat.money(fund.totalReturn, sign: true),
                    tone: FundFormat.tone(fund.totalReturn), part: "total", alignment: .leading)
            }
        }
    }

    private func figure(
        _ label: String, _ value: String, tone: FundTone, part: String, alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: Spacing.xs) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
            Text(verbatim: value)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(tone.style)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        // 名称与数值读成一句：「日收益 +243.06」。
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(key).\(part)")
    }
}
