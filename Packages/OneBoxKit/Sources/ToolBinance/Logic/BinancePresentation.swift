import Foundation
import OneBoxCore

/// BinanceMarketPresentation 是行情卡上的字：标题、合约一行、最新价、账户余额与数据中断的提示。
public struct BinanceMarketPresentation: Sendable, Equatable {
    public let symbol: String
    public let contract: String
    /// last 是最新成交价；还没有行情时是 nil，卡片上写「还没有行情」。
    public let last: String?
    public let account: String?
    /// isStale 为真时价格不是最新的，卡片上多一行说明。
    public let isStale: Bool

    public init(_ state: BinanceState) {
        symbol = state.symbol
        // 旧版云服务不回保证金模式，当时它只有逐仓一种。
        let margin = state.margin == "cross" ? BinanceMessages.crossMargin : BinanceMessages.isolatedMargin
        contract = BinanceMessages.contract(margin: margin, leverage: state.leverage)
        last = state.market.map { BinanceFormat.price($0.last) }
        account = state.account.map {
            BinanceMessages.account(
                wallet: BinanceFormat.money($0.wallet), available: BinanceFormat.money($0.available))
        }
        isStale = state.stale
    }
}

/// BinancePositionPresentation 是持仓的字：浮动盈亏、进度条与「详情」里的四个数。
public struct BinancePositionPresentation: Sendable, Equatable {
    public let pnl: String
    public let pnlTone: BinanceTone
    public let gauge: BinanceGauge?
    public let entryPrice: String
    public let markPrice: String
    public let quantity: String
    public let liquidation: String
    /// isUnmanaged 为真表示持仓不是 OneBox 开的：云服务不替它挂止盈单，也不允许在它上面下单。
    public let isUnmanaged: Bool

    /// impossibleLiquidationAbove 是强平价的上限：QQQ 的价格不可能到 10 万，强平价比它还高，说明价格永远碰不到。
    /// 取「大于」而不是「大于等于」，正好 10 万仍按价格显示。
    static let impossibleLiquidationAbove = 100_000.0

    public init(_ position: BinancePosition, leverage: Int) {
        pnl = BinanceFormat.dollar(position.unrealized)
        pnlTone = BinanceFormat.tone(position.unrealized)
        gauge = BinanceGauge.of(position, leverage: leverage)
        entryPrice = BinanceFormat.price(position.entry)
        markPrice = BinanceFormat.price(position.mark)
        quantity = BinanceFormat.qty(position.qty) + " " + BinanceMessages.lots
        liquidation = Self.liquidation(position.liquidation)
        isUnmanaged = !position.managed
    }

    /// liquidation 写强平价：永远碰不到的写两个短横线，不摆那一长串数字；币安没有给出（价格为 0）写单个破折号，
    /// 因为显示一个「没有」比显示 0.00 诚实，两种写法也彼此区分。
    static func liquidation(_ price: Double) -> String {
        if price > impossibleLiquidationAbove { return "--" }
        return price > 0 ? BinanceFormat.price(price) : Format.noFigure
    }
}

/// BinanceEntryPresentation 是挂着的开仓或加仓单的字。
public struct BinanceEntryPresentation: Sendable, Equatable {
    public let line: String
    /// isVerifying 为真时币安没有明确回应这张单，云服务正在向它核实。
    public let isVerifying: Bool
    /// filled 与 qty 是已成交与总数量，持仓卡片折叠时的那一句提示要用。
    public let filled: String
    public let qty: String

    public init(_ entry: BinanceEntry) {
        qty = BinanceFormat.qty(entry.qty)
        filled = BinanceFormat.qty(entry.filled)
        line = BinanceMessages.entryLine(
            label: BinanceFormat.sideLabel(entry.side), qty: qty, price: BinanceFormat.price(entry.price),
            filled: filled,
            ageSec: entry.ageSec)
        isVerifying = entry.status == BinanceEntry.verifying
    }
}

/// BinanceSidePresentation 是一个方向的卡片：标题、持仓、挂单，以及持仓不归 OneBox 管时不能下单的说明。
public struct BinanceSidePresentation: Sendable, Equatable {
    public let side: BinanceSide
    public let name: String
    public let title: String
    public let position: BinancePositionPresentation?
    public let entry: BinanceEntryPresentation?
    /// entryNote 是有持仓、又挂着加仓单时卡片上露出的一句：折叠起来之后，排着队的加仓单也不能从眼前消失。
    public let entryNote: String?
    /// unmanagedTitle 与 unmanagedReason 是持仓不是 OneBox 开的（又没有挂单）时详情里的说明：原因是云服务给的。
    public let unmanagedTitle: String?
    public let unmanagedReason: String?

    public init(side: BinanceSide, state: BinanceState) {
        let mine = state[side]
        self.side = side
        let name = BinanceFormat.sideName(side)
        self.name = name
        position = mine.position.map { BinancePositionPresentation($0, leverage: state.leverage) }
        entry = mine.entry.map(BinanceEntryPresentation.init)
        if position != nil {
            title = BinanceMessages.positionTitle(name)
        } else {
            title = entry != nil ? BinanceMessages.pendingTitle(name) : BinanceMessages.openTitle(name)
        }
        entryNote = position != nil ? entry.map { BinanceMessages.entryNote(filled: $0.filled, qty: $0.qty) } : nil
        if let position, position.isUnmanaged, entry == nil {
            unmanagedTitle = BinanceMessages.unmanagedTitle(name)
            unmanagedReason = mine.actions.add.reason
        } else {
            unmanagedTitle = nil
            unmanagedReason = nil
        }
    }
}
