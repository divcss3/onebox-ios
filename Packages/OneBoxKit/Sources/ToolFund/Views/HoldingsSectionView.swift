import OneBoxCore
import OneBoxDesign
import SwiftUI

/// HoldingsSectionView 是折叠的「持仓」：标题是一行小字加箭头，展开着时是一个分组，每只基金一行，点一行推入这只基金的详情页。
/// 展开或收起记在本机（`FundPreferences`），下次进来还是这样；排序的菜单在导航栏里（`FundSortMenu`），换排法时各行用弹簧挪到新位置。
struct HoldingsSectionView: View {
    let model: FundsViewModel
    let payload: FundsPayload

    private var expansion: Binding<Bool> {
        Binding(get: { model.holdingsOpen }, set: { model.setHoldingsOpen($0) })
    }

    var body: some View {
        DisclosureSection(identifier: "fund.holdings", isExpanded: expansion, headerInset: Spacing.lg) { _ in
            GroupedHeader(FundMessages.holdingsTitle)
        } content: {
            if payload.funds.isEmpty {
                GroupedSection {
                    Text(FundMessages.noHoldings)
                        .font(Typography.rowTitle)
                        .foregroundStyle(.inkSoft)
                        .padding(Spacing.lg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("fund.holdings.empty")
                }
            } else {
                // 用不着懒加载：持仓是个人的几只基金，不会长到滚动时才建视图。
                GroupedSection {
                    ForEach(model.sortedFunds) { fund in
                        // 链接按钮会把行里的文字拼成一句，顺序与分隔都由系统定；这里自己写好读法，标识也放在链接上。
                        NavigationLink(value: FundRoute(id: fund.id)) {
                            FundCardView(fund: fund)
                        }
                        .buttonStyle(.groupedRow)
                        .accessibilityLabel(FundPresentation.cardSummary(fund))
                        .accessibilityIdentifier("fund.card.\(fund.id)")
                    }
                }
                .animated(value: model.sort)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fund.holdingsSection")
    }
}

/// HoldingsPlaceholder 是持仓还没读到时的骨架：先把分组的位置占住，读到之后行换进来，页面不跳。
/// 读失败时不摆（汇总那一块已经写了原因与「重试」）。
struct HoldingsPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            GroupedHeader(FundMessages.holdingsTitle)
                .padding(.horizontal, Spacing.lg)
            GroupedSection {
                LoadingPlaceholder(rows: 5)
                    .padding(Spacing.lg)
            }
        }
    }
}

/// FundSortMenu 是导航栏里选持仓排序的菜单：点正在用的一项在升降序间切换，点另一项默认降序。
/// 用点开的菜单而不是分段控件：三项带着方向箭头，在窄屏与大字号下分段放不下；读屏读出现在的排法。
struct FundSortMenu: View {
    let model: FundsViewModel

    private var current: String {
        FundPresentation.sortTitle(model.sort.field, current: model.sort)
    }

    var body: some View {
        PageMenu(FundMessages.sortLabel, systemImage: "arrow.up.arrow.down", value: current) {
            ForEach(FundSortField.allCases, id: \.self) { field in
                Button {
                    model.pick(field)
                } label: {
                    let title = FundPresentation.sortTitle(field, current: model.sort)
                    if field == model.sort.field {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        }
        .accessibilityIdentifier("fund.sort")
    }
}
