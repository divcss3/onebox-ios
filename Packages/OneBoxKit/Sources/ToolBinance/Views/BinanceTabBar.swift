import SwiftUI

/// BinanceTabBar 是「持有仓位 / 当前委托」分段，样式与下单弹层里的 K 线周期相同（原生分段控件；无障碍字号下改为菜单）。
struct BinanceTabBar: View {
    @Binding var tab: BinanceMainTab
    let positionCount: Int
    let orderCount: Int

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let picker = Picker(BinanceMessages.tabsLabel, selection: $tab) {
            Text(tabTitle(.positions, positionCount)).tag(BinanceMainTab.positions)
            Text(tabTitle(.orders, orderCount)).tag(BinanceMainTab.orders)
        }
        .accessibilityIdentifier(typeSize.isAccessibilitySize ? "binance.tab.menu" : "binance.tab")
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private func tabTitle(_ value: BinanceMainTab, _ count: Int) -> String {
        let base = value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders
        return "\(base) \(count)"
    }
}
