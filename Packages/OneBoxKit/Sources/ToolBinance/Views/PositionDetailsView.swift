import OneBoxDesign
import SwiftUI

/// PositionDetailsView 是持仓的四个数：持仓均价、当前价、数量、强平价；不是 OneBox 开的持仓再多一句说明。
struct PositionDetailsView: View {
    let position: BinancePositionPresentation
    let identifier: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            // 手机上两列；字号放大后两列放不下，改成一列。
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    field(BinanceMessages.entryPrice, position.entryPrice, key: "entry")
                    field(BinanceMessages.markPrice, position.markPrice, key: "mark")
                    field(BinanceMessages.quantity, position.quantity, key: "qty")
                    field(BinanceMessages.liquidation, position.liquidation, key: "liquidation")
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: Spacing.lg, verticalSpacing: Spacing.lg) {
                    GridRow {
                        field(BinanceMessages.entryPrice, position.entryPrice, key: "entry")
                        field(BinanceMessages.markPrice, position.markPrice, key: "mark")
                    }
                    GridRow {
                        field(BinanceMessages.quantity, position.quantity, key: "qty")
                        field(BinanceMessages.liquidation, position.liquidation, key: "liquidation")
                    }
                }
            }
            if position.isUnmanaged {
                Divider()
                Text(BinanceMessages.unmanagedNote)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("\(identifier).unmanaged")
            }
        }
    }

    private func field(_ title: String, _ value: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            Text(value)
                .font(Typography.figure)
                .foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifier).\(key)")
    }
}
