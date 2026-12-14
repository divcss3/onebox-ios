import Foundation

/// BinanceOrderDraft 是用户在下单表单里填的数量与挂单价格。
/// 它只是数据：数量要收进什么范围，由 `BinanceOrderForm` 按此刻的状态说了算；范围变了再用 `fit` 收回来。
struct BinanceOrderDraft: Equatable, Sendable {
    var qty = BinanceOrderForm.defaultQty
    var limitPrice = ""

    /// fit 把数量收进新的范围：账户能开的数量变少了，数量不能停在新的上限之外。
    mutating func fit(maxQty: Double) {
        qty = BinanceQuantity.snap(qty, lower: BinanceQuantity.minimum, upper: maxQty)
    }
}

/// BinanceOrderRequest 是表单确认之后要发的单：空仓时开仓，有持仓时加仓。
enum BinanceOrderRequest: Equatable, Sendable {
    case open(BinanceOpenRequest)
    case add(BinanceAddRequest)
}

/// BinanceOrderForm 是下单表单此刻的样子：从状态、正在进行的操作与用户填的草稿算出来的纯数据，行为逐条对应 Web 的 `OrderForm.vue`。
/// 每次重绘都重新算一遍，所以状态每秒来一份新的也不会冲掉用户填的东西。
struct BinanceOrderForm: Equatable, Sendable {
    /// 数量从 1 张起、步进 0.5。
    static let defaultQty = 1.0
    /// openTpUsdPerLot 是开仓默认止盈：每张成交后止盈价相对均价偏移 8 美元，云服务用整笔 `tp_usd` 记账（止盈价 = 均价 ± tp_usd ÷ 数量）。
    static let openTpUsdPerLot = 8

    /// parseTPPattern 与云服务 `parseTP` 一致：正数、至多两位小数。
    static let parseTPPattern = #"^[0-9]{1,6}(\.[0-9]{1,2})?$"#

    /// ConfirmKey 是第二步确认针对的内容：它一变，已经进入的确认态就作废，旧的「是」不能拿去确认新的订单。
    struct ConfirmKey: Hashable {
        let qty: Double
        let limitPrice: String
    }

    let side: BinanceSide
    /// isAdding 为真时表单是给现有的持仓加仓，否则是开新仓。加仓沿用持仓现在的止盈目标：只有开仓才带 `tp_usd`。
    let isAdding: Bool
    /// verdict 是云服务对这个操作的回答：能不能下单由它说了算（数据过期、已有挂单……），页面只负责把原因摆出来。
    let verdict: BinanceAction
    /// hasRoom 为假时账户连最小的一档（0.5 张）也开不了。
    let hasRoom: Bool
    /// hasQuote 为假时还没有行情：挂单价由云服务在下单那一刻读盘口决定，页面只需要知道有没有行情。
    let hasQuote: Bool
    /// isIdle 为假时有一个操作正在进行：页面同一时刻只做一件事。
    let isIdle: Bool
    let maxQty: Double
    /// qty 是滑块上的数量：草稿里的数收进了 `0.5...maxQty`。
    let qty: Double

    init(state: BinanceState, side: BinanceSide, busy: BinanceBusy?, draft: BinanceOrderDraft) {
        let mine = state[side]
        let position = mine.position
        let upper = max(BinanceQuantity.minimum, BinanceQuantity.floorMax(state.limits.maxQty))
        let quantity = BinanceQuantity.snap(draft.qty, lower: BinanceQuantity.minimum, upper: upper)
        self.side = side
        isAdding = position != nil
        verdict = position != nil ? mine.actions.add : mine.actions.open
        hasRoom = state.limits.maxQty >= BinanceQuantity.minimum
        hasQuote = state.market != nil
        isIdle = busy == nil
        maxQty = upper
        qty = quantity
        limitPrice = draft.limitPrice
        priceError = BinanceEntryPrice.error(for: draft.limitPrice)
    }

    /// openTpUSD 把数量换成开仓请求的 `tp_usd` 文本：每张 8 美元 × 数量，用十分位整数算，避免浮点误差。
    static func openTpUSD(qty: Double) -> String {
        let tenths = Int((qty * 10).rounded())
        let value = Double(tenths * openTpUsdPerLot) / 10
        return BinanceFormat.profitText(value)
    }

    /// snapQty 把滑块给的数收到 0.5 张的网格上，并收进账户能开的范围。
    func snapQty(_ value: Double) -> Double {
        BinanceQuantity.snap(value, lower: BinanceQuantity.minimum, upper: maxQty)
    }

    // MARK: 能不能下单

    let limitPrice: String
    let priceError: String?

    /// isReady 为真时才能点下单：云服务允许、账户开得了至少一档（0.5 张）、有行情、挂单价格格式对、没有别的操作在进行。
    var isReady: Bool { verdict.allowed && hasRoom && hasQuote && priceError == nil && isIdle }

    /// confirmKey 是第二步确认针对的内容。
    var confirmKey: ConfirmKey { ConfirmKey(qty: qty, limitPrice: limitPrice) }

    // MARK: 文字

    private var name: String { BinanceFormat.sideName(side) }

    /// formTitle 是表单标题行上的字：开仓或加仓。
    var formTitle: String {
        isAdding ? BinanceMessages.addTitle(name) : BinanceMessages.openTitle(name)
    }

    /// startTitle 是第一步按钮的字：挂单。
    var startTitle: String {
        isAdding ? BinanceMessages.startAdd(name) : BinanceMessages.startOpen(BinanceFormat.sideLabel(side))
    }

    /// confirmTitle 是第二步按钮的字：只写确认动作，不写数量与止盈。
    var confirmTitle: String {
        if isAdding { return BinanceMessages.confirmAdd(name: name) }
        return BinanceMessages.confirmOpen(label: BinanceFormat.sideLabel(side))
    }

    /// quantityValue 是数量一行右侧加粗的数字，quantityTail 是它后面的说明。
    var quantityValue: String { BinanceFormat.qty(qty) }
    var quantityTail: String { BinanceMessages.quantityReadout(max: BinanceFormat.qty(hasRoom ? maxQty : 0)) }

    /// limitPriceLabel 是标题行旁展示的配置价；没设或格式不对时不显示。
    var limitPriceLabel: String? {
        guard let raw = BinanceEntryPrice.forAPI(limitPrice) else { return nil }
        if let value = Double(raw) { return BinanceFormat.price(value) }
        return raw
    }

    // MARK: 订单

    /// request 是确认之后要发的单。加仓不带止盈目标，云服务沿用这个方向原来的。
    func request() -> BinanceOrderRequest {
        let price = BinanceEntryPrice.forAPI(limitPrice)
        if isAdding { return .add(BinanceAddRequest(side: side, qty: qty, price: price)) }
        return .open(BinanceOpenRequest(side: side, qty: qty, tpUSD: Self.openTpUSD(qty: qty), price: price))
    }
}
