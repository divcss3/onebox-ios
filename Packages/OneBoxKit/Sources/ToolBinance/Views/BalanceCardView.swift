import OneBoxCore
import OneBoxDesign
import SwiftUI

/// BalanceCardView 是页面顶部的账户总余额：USDT 计价的钱包余额汇总与已开通钱包明细，不包含合约未实现盈亏。
struct BalanceCardView: View {
    let balance: BinanceAccountBalance?
    let error: String

    private var activeWallets: [BinanceWalletBalance] {
        (balance?.wallets ?? []).filter { $0.activate }
    }

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(BinanceMessages.totalBalance)
                        .font(Typography.caption)
                        .foregroundStyle(.inkSoft)
                    Spacer(minLength: Spacing.sm)
                    if let balance {
                        Text(verbatim: BinanceBalanceFormat.usdt(balance.total) + " " + balance.quoteAsset)
                            .font(Typography.figure)
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .accessibilityIdentifier("binance.balance.total")
                    } else {
                        Text(verbatim: Format.noFigure)
                            .font(Typography.figure)
                            .foregroundStyle(.ink)
                            .accessibilityIdentifier("binance.balance.total")
                    }
                }
                if let balance, !activeWallets.isEmpty {
                    Text(
                        verbatim: activeWallets.map {
                            "\($0.walletName) \(BinanceBalanceFormat.usdt($0.balance)) \(balance.quoteAsset)"
                        }.joined(separator: " · ")
                    )
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("binance.balance.wallets")
                }
                if !error.isEmpty {
                    Text(error)
                        .font(Typography.caption)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("binance.balance.error")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("binance.balance.card")
    }
}
