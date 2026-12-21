import OneBoxDesign
import SwiftUI

/// PairSortSheet 是长按交易对卡片弹出的排序弹层：垂直列表，名字在左，系统的拖动柄在右，拖完就保存。
/// 一直保持编辑态，所以手柄不用先进「编辑」；不挂 onDelete，左边就不会长出删除圆钮。
struct PairSortSheet: View {
    @Bindable var model: BinanceViewModel
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if !model.pairOrderError.isEmpty {
                    Text(model.pairOrderError)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("binance.pair.sort.error")
                }
                ForEach(model.pairs) { pair in
                    Text(BinanceFormat.pairName(pair.symbol))
                        .font(Typography.rowTitle)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .listRowBackground(Token.surface)
                        .accessibilityIdentifier("binance.pair.sort.\(pair.symbol)")
                }
                .onMove { offsets, destination in
                    model.movePair(fromOffsets: offsets, toOffset: destination)
                }
            }
            .environment(\.editMode, .constant(.active))
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Token.canvas)
            .navigationTitle(BinanceMessages.sortPairs)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(BinanceMessages.done, action: onDone)
                        .accessibilityIdentifier("binance.pair.sort.done")
                }
            }
        }
        .sheetDetents([.medium, .large])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.pair.sort.sheet")
    }
}
