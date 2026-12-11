import Foundation

/// BinanceOrderDraft 是用户在下单表单里填的三样：数量、止盈金额、有没有动过止盈金额的滑块。
/// 它只是数据：数量与金额要收进什么范围，由 `BinanceOrderForm` 按此刻的状态说了算；范围变了再用 `fit` 收回来。
struct BinanceOrderDraft: Equatable, Sendable {
    var qty = BinanceOrderForm.defaultQty
    var profit = BinanceOrderForm.defaultProfit
    /// moved 为假时，加仓沿用持仓现在的止盈目标：滑块只是站在那个位置上，不往云服务送新的目标。
    var moved = false

    /// fit 把两项收进新的范围：账户能开的数量变少了，数量不能停在新的上限之外；
    /// 张数变少了，原来选的金额可能够不着，收回到新的最远处，不留在滑块外面。
    mutating func fit(maxQty: Double, maxProfit: Double) {
        qty = BinanceQuantity.snap(qty, lower: BinanceQuantity.minimum, upper: maxQty)
        profit = min(profit, maxProfit)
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
    /// 数量从 1 张起；止盈金额从 5 美元起；金额滑块步长 0.2 美元、每张合约最远调到 10 美元
    /// （和止盈价滑块「最远离现价 10 美元」同一个量级）。
    static let defaultQty = 1.0
    static let defaultProfit = 5.0
    static let profitStep = 0.2
    static let profitPerLot = 10.0

    /// ConfirmKey 是第二步确认针对的内容：它一变，已经进入的确认态就作废，旧的「是」不能拿去确认新的订单。
    struct ConfirmKey: Hashable {
        let qty: Double
        let profit: Double
        let keepsTarget: Bool
    }

    let side: BinanceSide
    /// isAdding 为真时表单是给现有的持仓加仓，否则是开新仓。
    let isAdding: Bool
    /// verdict 是云服务对这个操作的回答：能不能下单由它说了算（数据过期、已有挂单……），页面只负责把原因摆出来。
    let verdict: BinanceAction
    /// hasRoom 为假时账户连最小的 0.1 张也开不了。
    let hasRoom: Bool
    /// hasQuote 为假时还没有行情：挂单价由云服务在下单那一刻读盘口决定，页面只需要知道有没有行情。
    let hasQuote: Bool
    /// isIdle 为假时有一个操作正在进行：页面同一时刻只做一件事。
    let isIdle: Bool
    let maxQty: Double
    /// qty 是滑块上的数量：草稿里的数收进了 `0.1...maxQty`。
    let qty: Double
    let maxProfit: Double
    /// currentTarget 是持仓现在的止盈目标（美元）；空仓是 0。
    let currentTarget: Double
    /// keepsTarget 为真时加仓沿用现在的目标：滑块没动过。
    let keepsTarget: Bool
    /// profit 是滑块上的止盈金额：沿用时站在离现有目标最近的一格上，否则是用户拖到的数。
    let profit: Double

    init(state: BinanceState, side: BinanceSide, busy: BinanceBusy?, draft: BinanceOrderDraft) {
        let mine = state[side]
        let position = mine.position
        let upper = max(BinanceQuantity.minimum, BinanceQuantity.floorMax(state.limits.maxQty))
        let quantity = BinanceQuantity.snap(draft.qty, lower: BinanceQuantity.minimum, upper: upper)
        let top = BinanceQuantity.maxProfit(totalLots: (position?.qty ?? 0) + quantity, perLot: Self.profitPerLot)
        let target = position?.tpUSD ?? 0
        let keeps = position != nil && !draft.moved
        self.side = side
        isAdding = position != nil
        verdict = position != nil ? mine.actions.add : mine.actions.open
        hasRoom = state.limits.maxQty >= BinanceQuantity.minimum
        hasQuote = state.market != nil
        isIdle = busy == nil
        maxQty = upper
        qty = quantity
        maxProfit = top
        currentTarget = target
        keepsTarget = keeps
        // 沿用时滑块站在最近的一格上（现有的目标不一定正好在 0.2 的整数倍上），读数照实写现有的目标。
        // 没有沿用时草稿里的金额可能比刚缩小的上限还大：这一帧先收进去，草稿随后由 `fit` 追上。
        profit =
            keeps
            ? Self.snapProfit(target > 0 ? target : Self.defaultProfit, max: top) : min(draft.profit, top)
    }

    /// snapProfit 取到最近的一格，并收进滑块的范围。乘 0.2 会带出浮点噪声（78 * 0.2 是 15.600000000000001），
    /// 所以按「每美元五格」来乘除。
    static func snapProfit(_ amount: Double, max upper: Double) -> Double {
        min(upper, max(profitStep, (amount * 5).rounded() / 5))
    }

    func snapProfit(_ amount: Double) -> Double {
        Self.snapProfit(amount, max: maxProfit)
    }

    /// snapQty 把滑块给的数收到 0.1 张的网格上，并收进账户能开的范围。
    func snapQty(_ value: Double) -> Double {
        BinanceQuantity.snap(value, lower: BinanceQuantity.minimum, upper: maxQty)
    }

    // MARK: 能不能下单

    /// isReady 为真时才能点下单：云服务允许、账户开得了至少 0.1 张、有行情、没有别的操作在进行。
    var isReady: Bool { verdict.allowed && hasRoom && hasQuote && isIdle }

    /// confirmKey 是第二步确认针对的内容。
    var confirmKey: ConfirmKey { ConfirmKey(qty: qty, profit: profit, keepsTarget: keepsTarget) }

    // MARK: 文字

    private var name: String { BinanceFormat.sideName(side) }

    /// startTitle 是第一步按钮的字：挂单。
    var startTitle: String {
        isAdding ? BinanceMessages.startAdd(name) : BinanceMessages.startOpen(BinanceFormat.sideLabel(side))
    }

    /// confirmTitle 是第二步按钮的字：把要下的单写全。
    var confirmTitle: String {
        let quantity = BinanceFormat.qty(qty)
        let amount = BinanceFormat.profitText(profit)
        if isAdding {
            return keepsTarget
                ? BinanceMessages.confirmAdd(name: name, qty: quantity)
                : BinanceMessages.confirmAddTarget(name: name, qty: quantity, amount: amount)
        }
        return BinanceMessages.confirmOpen(label: BinanceFormat.sideLabel(side), qty: quantity, amount: amount)
    }

    /// quantityValue 是数量一行右侧加粗的数字，quantityTail 是它后面的说明。
    var quantityValue: String { BinanceFormat.qty(qty) }
    var quantityTail: String { BinanceMessages.quantityReadout(max: BinanceFormat.qty(hasRoom ? maxQty : 0)) }

    /// profitValue 是止盈金额一行右侧加粗的数字：沿用时照实写现有的目标（两位小数，不是滑块站的那一格），否则是滑块上的数。
    var profitValue: String {
        keepsTarget ? BinanceFormat.money(currentTarget) : BinanceFormat.profitText(profit)
    }

    /// profitSpeech 是止盈金额滑块读给读屏软件听的话。
    var profitSpeech: String {
        keepsTarget
            ? BinanceMessages.profitKeptSpeech(BinanceFormat.money(currentTarget))
            : BinanceFormat.profitText(profit) + BinanceMessages.profitUnit
    }

    // MARK: 订单

    /// request 是确认之后要发的单。加仓时滑块没动过就不带止盈目标，云服务沿用这个方向原来的。
    func request() -> BinanceOrderRequest {
        let amount = BinanceFormat.profitText(profit)
        if isAdding {
            return .add(BinanceAddRequest(side: side, qty: qty, tpUSD: keepsTarget ? nil : amount))
        }
        return .open(BinanceOpenRequest(side: side, qty: qty, tpUSD: amount))
    }
}
