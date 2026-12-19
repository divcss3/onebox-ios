import OneBoxDesign
import SwiftUI

/// BinanceTabBar 是「持有仓位 / 当前委托」分段，带数量徽标。
struct BinanceTabBar: View {
    @Binding var tab: BinanceMainTab
    let positionCount: Int
    let orderCount: Int

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                accessibilityTabs
            } else {
                compactTabs
            }
        }
    }

    private var accessibilityTabs: some View {
        Picker("", selection: $tab) {
            Text(tabTitle(.positions, positionCount)).tag(BinanceMainTab.positions)
            Text(tabTitle(.orders, orderCount)).tag(BinanceMainTab.orders)
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("binance.tab.menu")
    }

    private var compactTabs: some View {
        HStack(spacing: Spacing.xs) {
            tabButton(.positions, positionCount)
            tabButton(.orders, orderCount)
        }
        .padding(Spacing.xs)
        .background(Token.shade.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
    }

    private func tabButton(_ value: BinanceMainTab, _ count: Int) -> some View {
        Button {
            tab = value
        } label: {
            BinanceTabButtonLabel(value: value, count: count, selected: tab == value)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(value == .positions ? "binance.tab.positions" : "binance.tab.orders")
    }

    private func tabTitle(_ value: BinanceMainTab, _ count: Int) -> String {
        let base = value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders
        return "\(base) \(count)"
    }
}

private struct BinanceTabButtonLabel: View {
    let value: BinanceMainTab
    let count: Int
    let selected: Bool

    private var title: String {
        value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(title)
            countBadge
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.sm)
        .background(tabFill)
        .clipShape(RoundedRectangle(cornerRadius: Radius.control))
    }

    private var countBadge: some View {
        Text("\(count)")
            .font(Typography.caption.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(selected ? Token.accent.opacity(0.2) : Token.shade.opacity(0.08))
            .clipShape(Capsule())
    }

    @ViewBuilder
    private var tabFill: some View {
        if selected {
            Token.surface
        }
    }
}
