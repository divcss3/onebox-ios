import SwiftUI

/// BinanceTabBar 是「持有仓位 / 当前委托」分段，样式与下单弹层里的 K 线周期相同（原生分段控件）。
struct BinanceTabBar: View {
    @Binding var tab: BinanceMainTab
    let positionCount: Int
    let orderCount: Int

    var body: some View {
        Picker(BinanceMessages.tabsLabel, selection: $tab) {
            Text(tabTitle(.positions, positionCount)).tag(BinanceMainTab.positions)
            Text(tabTitle(.orders, orderCount)).tag(BinanceMainTab.orders)
        }
        .pickerStyle(.segmented)
        .controlSize(.small)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier("binance.tab")
    }

    private func tabTitle(_ value: BinanceMainTab, _ count: Int) -> String {
        let base = value == .positions ? BinanceMessages.tabPositions : BinanceMessages.tabOrders
        return "\(base) \(count)"
    }
}
