import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundCardView 是一只基金的一行：第一行是类型图标、名字（名字是空白就写代码）与右侧带涨跌色的日涨跌幅胶囊；
/// 第二行是「代码 · 月-日」与定投、待确认的徽标，普通字号下固定一行不折；下面是市值、日收益、总收益三个数（后两列靠右）。
/// 排版对应 Web 的 `FundCard.vue` 收起时的样子。持仓列表里它是分组中的一行，整行是进详情页的入口，不画右箭头；
/// 详情页顶上是同一行（放在自己的分组里）。
/// `idPrefix` 让两处各部分的无障碍标识不重名（列表 `fund.card`，详情 `fund.detail`）；
/// 列表里的行被链接按钮合成了一个元素，各部分的标识用不上，整行的标识与读法由链接自己给（见 `HoldingsSectionView`）。
struct FundCardView: View {
    let fund: Fund
    var idPrefix = "fund.card"

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                titleRow
                codeRow
            }
            figures
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var key: String { "\(idPrefix).\(fund.id)" }

    // MARK: 名字一行

    /// titleRow 是图标、名字与右边的日涨跌幅胶囊；普通字号下固定一行，胶囊靠右，
    /// 辅助功能字号下胶囊放到名字下面，名字不被挤成一两个字一行。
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
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("\(key).name")
        }
    }

    @ViewBuilder private var changeBadge: some View {
        if let change = FundPresentation.changeText(fund) {
            Text(verbatim: change)
                .font(.footnote.weight(.semibold).monospacedDigit())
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

    /// codeRow 是「代码 · 月-日」与定投、待确认的徽标：普通字号下排在同一行、不折行；
    /// 辅助功能字号下才把徽标换到下一行，免得日期被折成两截。
    private var codeRow: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    codeText
                    badges
                }
            } else {
                HStack(alignment: .center, spacing: Spacing.sm) {
                    codeText
                    badges
                    Spacer(minLength: 0)
                }
            }
        }
        .font(.footnote.monospacedDigit())
    }

    private var codeText: some View {
        Text(verbatim: FundPresentation.codeLine(fund))
            .foregroundStyle(.inkSoft)
            .lineLimit(1)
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

    @ViewBuilder private var figures: some View {
        if typeSize.isAccessibilitySize {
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
        } else {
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
        }
    }

    private func figure(
        _ label: String, _ value: String, tone: FundTone, part: String, alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: Spacing.xs) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(.inkSoft)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(tone.style)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        // 名称与数值读成一句：「日收益 +243.06」。
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(key).\(part)")
    }
}
