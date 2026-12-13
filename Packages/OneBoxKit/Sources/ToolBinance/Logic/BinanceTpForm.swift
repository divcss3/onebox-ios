import Foundation

/// BinanceTpForm 是「调整止盈价」与「一键平仓」此刻的样子：从持仓、最新成交价、云服务的回答、正在进行的操作与用户拖出来的价格算出来的纯数据，
/// 行为逐条对应 Web 的 `TpAdjuster.vue`。每次重绘都重新算一遍，所以现价每秒跳一下，范围跟着平移而选好的价格不会跟着挪。
struct BinanceTpForm: Equatable, Sendable {
    /// Mode 是这一块能摆什么：旧版云服务不回这一项、还没有行情、没有价格可选，都只说明原因，不摆滑块。
    enum Mode: Equatable, Sendable {
        case outdated
        case noQuote
        case noRange
        case adjusting(BinanceTakeProfit.PriceRange)
    }

    /// Notice 是止盈单本身的毛病：正常的止盈价已经写在右侧，缺失和失败才需要额外提醒。
    struct Notice: Equatable, Sendable {
        let text: String
        /// isFailure 为真时是挂单失败（红色、立刻读出），否则是还没挂上（黄色）。
        let isFailure: Bool
    }

    let side: BinanceSide
    let mode: Mode
    let notice: Notice?
    /// placed 是止盈单现在挂的价格，美分；0 表示还没有（没挂上或不知道）。
    let placed: Int
    /// at 是滑块此刻站的价格，美分：没拖过时站在离止盈单最近的一格（止盈单还没有价格就站在离现价最近的一头），
    /// 拖过的价格要收进范围——现价在动，范围跟着平移，选好的价格被它追上时只能停在边上。没有可选范围时是 0。
    let at: Int
    /// hasPicked 为真时用户拖过滑块：读数写选中的价格与它离现价多远，否则写止盈单现在的价格。
    let hasPicked: Bool
    let isIdle: Bool
    let isAllowed: Bool
    /// isChanged 为真时选中的价格和止盈单现在的不一样，才有东西可改。
    let isChanged: Bool
    /// reason 是云服务不让做时给的原因：改止盈价与一键平仓走同一道关口，原因通常一样，只说一次，先说改止盈价的。
    let reason: String?
    /// closeVerdict 是云服务对「一键平仓」的回答；旧版云服务不回这一项，是 nil，按钮仍画但禁用。
    let closeVerdict: BinanceAction?
    private let last: Int

    init(
        position: BinancePosition, last: Double?, verdict: BinanceAction?, closeVerdict: BinanceAction? = nil,
        busy: BinanceBusy?, picked: Int?
    ) {
        side = position.side
        self.closeVerdict = closeVerdict
        self.last = BinanceTakeProfit.toCents(last ?? 0)
        let range = last.flatMap { BinanceTakeProfit.range(side: position.side, last: $0, entry: position.entry) }
        if verdict == nil {
            mode = .outdated
        } else if last == nil {
            mode = .noQuote
        } else if let range {
            mode = .adjusting(range)
        } else {
            mode = .noRange
        }
        let placed = BinanceTakeProfit.toCents(position.tp?.price ?? 0)
        self.placed = placed
        if let range {
            if let picked {
                at = range.clamp(picked)
            } else {
                at = range.clamp(BinanceTakeProfit.nearestStep(placed > 0 ? placed : self.last))
            }
        } else {
            at = 0
        }
        hasPicked = picked != nil
        isIdle = busy == nil
        isAllowed = verdict?.allowed == true
        isChanged = picked != nil && at != placed
        reason = Self.reason(of: verdict) ?? Self.reason(of: closeVerdict)
        notice = Self.notice(for: position.tp)
    }

    /// reason 取云服务拒绝时说的原因；允许、没有回答或没说原因都是 nil。
    private static func reason(of verdict: BinanceAction?) -> String? {
        guard let verdict, !verdict.allowed, let reason = verdict.reason, !reason.isEmpty else { return nil }
        return reason
    }

    private static func notice(for protect: BinanceProtect?) -> Notice? {
        guard let protect, protect.status != BinanceProtect.working else { return nil }
        return Notice(text: BinanceFormat.protect(protect), isFailure: protect.status == BinanceProtect.failed)
    }

    /// isReady 为真时才能点「改止盈价」：有范围可选（没有行情、没有价格可选时 `at` 是 0，不能拿去当价格发出去）、
    /// 云服务允许、选中的价格和现在的不同、没有别的操作在进行。
    var isReady: Bool { range != nil && isAllowed && isChanged && isIdle }

    /// range 是滑块的范围；不在调整的模式下是 nil。
    var range: BinanceTakeProfit.PriceRange? {
        if case .adjusting(let range) = mode { return range }
        return nil
    }

    /// showsClose 为真时画「一键平仓」；与管理持仓的止盈区一起出现，旧版云服务没有 close 时仍然画，只是禁用。
    var showsClose: Bool { true }

    /// closeOutdated 为真时云服务不认识一键平仓，按钮禁用并显示固定说明。
    var closeOutdated: Bool { closeVerdict == nil }

    /// isCloseReady 为真时才能点「一键平仓」：云服务允许、没有别的操作在进行。
    var isCloseReady: Bool { closeVerdict?.allowed == true && isIdle }

    /// closeRequest 是点「一键平仓」之后要发的请求；还不能平时是 nil。请求里只有方向，价格由云服务按它读到的盘口定。
    func closeRequest() -> BinanceCloseRequest? {
        isCloseReady ? BinanceCloseRequest(side: side) : nil
    }

    // MARK: 文字

    /// currentText 是没拖过滑块时的读数：止盈单现在挂的价格；还没有价格写破折号。
    var currentText: String {
        BinanceMessages.tpCurrent(placed > 0 ? BinanceFormat.price(Double(placed) / 100) : "—")
    }

    /// pickedPrice 是拖过之后加粗的读数，gapText 是它后面括号里的话：现价到选中价格的距离。
    var pickedPrice: String { BinanceFormat.price(Double(at) / 100) }
    var gapText: String {
        BinanceMessages.tpGap(side: side, distance: BinanceFormat.price(Double(abs(at - last)) / 100))
    }

    /// loText 与 hiText 是滑块两端的价格。
    var loText: String { range.map { BinanceFormat.price(Double($0.lo) / 100) } ?? "" }
    var hiText: String { range.map { BinanceFormat.price(Double($0.hi) / 100) } ?? "" }

    /// applyTitle 是按钮上的字：拖过之后写明要改成多少。
    var applyTitle: String {
        isChanged ? BinanceMessages.tpApplyTo(BinanceTakeProfit.centsText(at)) : BinanceMessages.tpApply
    }

    /// request 是点按钮之后要发的请求；还不能改时是 nil。价格是十进制文本，云服务按它精确解析。
    func request() -> BinanceTpRequest? {
        isReady ? BinanceTpRequest(side: side, tpPrice: BinanceTakeProfit.centsText(at)) : nil
    }
}
