import OneBoxDesign
import SwiftUI

/// BinanceTabBar 是「持有仓位 / 当前委托」分段，带数量徽标。
struct BinanceTabBar: View {
    @Binding var tab: BinanceMainTab
    let positionCount: Int
    let orderCount: Int

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            Picker("", selection: $tab) {
                Text(tabTitle(.positions, positionCount)).tag(BinanceMainTab.positions)
                Text(tabTitle(.orders, orderCount)).tag(BinanceMainTab.orders)
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: Spacing.xs) {
                tabButton(.positions, positionCount)
                tabButton(.orders, orderCount)
            }
            .padding(Spacing.xs)
            .background(Token.shade.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
        }
    }

    @ViewBuilder
    private func tabButton(_ value: BinanceMainTab, _ count: Int) -> some View {
        let selected = tab == value
        Button {
            tab = value
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders)
                Text("\(count)")
                    .font(Typography.caption.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(selected ? Token.accent.opacity(0.2) : Token.shade.opacity(0.08))
                    .clipShape(Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.sm)
            .background(selected ? Token.surface : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(value == .positions ? "binance.tab.positions" : "binance.tab.orders")
    }

    private func tabTitle(_ value: BinanceMainTab, _ count: Int) -> String {
        let base = value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders
        return "\(base) \(count)"
    }
}
