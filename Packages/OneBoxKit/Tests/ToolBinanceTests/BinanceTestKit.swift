import Foundation
import OneBoxCore
import OneBoxTestSupport

@testable import ToolBinance

// 样例数据对应 Web 的 `fixtures.ts`：一份「一切正常、两个方向都空仓、可以下单」的状态，和按需改动它的几个小函数。
// 数字都是编出来的，不取自真实账户。

func makeProtect(price: Double = 616.09, status: String = "working", error: String? = nil) -> BinanceProtect {
    BinanceProtect(price: price, status: status, error: error)
}

func makePosition(
    side: BinanceSide = .long, qty: Double = 4, entry: Double = 612.34, mark: Double = 614.1, unrealized: Double = 7.04,
    liquidation: Double = 495.2, managed: Bool = true, tpUSD: Double = 15, tp: BinanceProtect? = makeProtect()
) -> BinancePosition {
    BinancePosition(
        side: side, qty: qty, entry: entry, mark: mark, unrealized: unrealized, liquidation: liquidation,
        managed: managed,
        tpUSD: tpUSD, tp: tp)
}

func makeEntry(
    side: BinanceSide = .long, qty: Double = 4, filled: Double = 1, price: Double = 612.34, status: String = "working",
    ageSec: Int = 12
) -> BinanceEntry {
    BinanceEntry(side: side, qty: qty, filled: filled, price: price, status: status, ageSec: ageSec)
}

/// emptyActions 是空仓时一个方向上的几个按钮：能开，不能加仓、不能撤、没有止盈单可改、没有仓位可平。
func emptyActions() -> BinanceActions {
    BinanceActions(
        open: BinanceAction(allowed: true), add: BinanceAction(allowed: false, reason: "没有持仓，不能加仓"),
        cancel: BinanceAction(allowed: false, reason: "没有挂着的开仓单"),
        tp: BinanceAction(allowed: false, reason: "当前没有持仓，没有止盈单可以调整"),
        close: BinanceAction(allowed: false, reason: "当前没有持仓，没有仓位可以平"))
}

func makeSide(
    position: BinancePosition? = nil, entry: BinanceEntry? = nil, actions: BinanceActions = emptyActions()
) -> BinanceSideState {
    BinanceSideState(position: position, entry: entry, actions: actions)
}

let sampleEvents = [
    BinanceEvent(at: 1_795_579_140_000, message: "开仓单已成交"),
    BinanceEvent(at: 1_795_579_110_000, message: "已挂出开仓单：做多 4 @ 612.34"),
]

func makeState(
    symbol: String = "QQQUSDT", leverage: Int = 10, margin: String? = "cross", stale: Bool = false,
    problem: BinanceProblem? = nil, market: BinanceMarket? = BinanceMarket(last: 612.34),
    account: BinanceAccount? = BinanceAccount(wallet: 1012.5, available: 1012.5), maxQty: Double = 8,
    long: BinanceSideState = makeSide(), short: BinanceSideState = makeSide(), events: [BinanceEvent] = sampleEvents
) -> BinanceState {
    BinanceState(
        symbol: symbol, leverage: leverage, margin: margin, serverTime: 1_795_579_200_000,
        observedAt: 1_795_579_200_000,
        stale: stale, ready: problem == nil, problem: problem, market: market, account: account,
        limits: BinanceLimits(maxQty: maxQty), long: long, short: short, events: events)
}

let holdingActions = BinanceActions(
    open: BinanceAction(allowed: false, reason: "已有持仓，请用加仓"), add: BinanceAction(allowed: true),
    cancel: BinanceAction(allowed: false, reason: "没有挂着的开仓单"), tp: BinanceAction(allowed: true),
    close: BinanceAction(allowed: true))

/// holdingState 是 `side` 方向已有一个由 OneBox 开出的持仓：可以加仓、不能再开新仓；另一个方向照旧空仓。
func holdingState(side: BinanceSide = .long, unrealized: Double = 7.04, stale: Bool = false) -> BinanceState {
    let held = makeSide(position: makePosition(side: side, unrealized: unrealized), actions: holdingActions)
    return makeState(stale: stale, long: side == .long ? held : makeSide(), short: side == .short ? held : makeSide())
}

/// pendingState 是 `side` 方向的开仓单已挂出、还没成交。
func pendingState(side: BinanceSide = .long, status: String = "working") -> BinanceState {
    let waiting = makeSide(
        entry: makeEntry(side: side, status: status),
        actions: BinanceActions(
            open: BinanceAction(allowed: false, reason: "已有挂着的开仓单"),
            add: BinanceAction(allowed: false, reason: "已有挂着的开仓单"), cancel: BinanceAction(allowed: true),
            tp: BinanceAction(allowed: false, reason: "当前没有持仓，没有止盈单可以调整"),
            close: BinanceAction(allowed: false, reason: "当前没有持仓，没有仓位可以平")))
    return makeState(long: side == .long ? waiting : makeSide(), short: side == .short ? waiting : makeSide())
}

let okLink = BinanceLink(status: BinanceLink.ok, message: "")

func makeReply(
    _ state: BinanceState? = makeState(), link: BinanceLink = okLink, stats: BinanceStats? = nil
) -> BinanceReply {
    BinanceReply(link: link, state: state.map(BinanceStateReading.current) ?? .absent, stats: stats)
}

func makeStats(total: Double = 12.5) -> BinanceStats {
    func period(_ label: String, _ pnl: Double, _ opening: Double = 1000) -> BinancePeriod {
        BinancePeriod(label: label, pnl: pnl, opening: opening, ratio: opening > 0 ? pnl / opening : 0)
    }
    return BinanceStats(
        startCapital: 1000, capital: 1000 + total, total: period("total", total),
        today: period("2026-11-24", 3.2, 1009.3),
        month: period("2026-11", 12.5), year: period("2026", 12.5))
}

/// TradeCall 记下假接口收到的一次下单类请求。
enum TradeCall: Equatable {
    case open(BinanceOpenRequest)
    case add(BinanceAddRequest)
    case cancel(BinanceCancelRequest)
    case setTp(BinanceTpRequest)
    case close(BinanceCloseRequest)
}

/// ScriptedBinanceAPI 是按剧本回答的假接口：能停在半路，也能记下被问了几次；下单类请求另有一套剧本。
@MainActor
final class ScriptedBinanceAPI: BinanceStateAPI, BinanceTradeAPI {
    var answer: () -> Result<BinanceReply, ApiError> = { .success(makeReply()) }
    var throwsCancellation = false
    let hold = Hold()
    /// firstCallHold 只拦第一次请求：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstCallHold = Hold()

    private(set) var calls = 0

    /// tradeAnswer 是下单类请求的回答；默认成功，回一份「空仓、可以下单」的状态。
    var tradeAnswer: () -> Result<BinanceReply, ApiError> = { .success(makeReply()) }
    /// tradeThrowsCancellation 为真时，下单类请求以取消收场（页面被换掉时请求就是这样结束的）。
    var tradeThrowsCancellation = false
    /// tradeHold 拦住下单类请求：让测试在请求在途时看按钮与读取的样子。
    let tradeHold = Hold()
    /// trades 是收到的下单类请求，按先后。
    private(set) var trades: [TradeCall] = []

    func state() async throws -> BinanceReply {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }

    func open(_ request: BinanceOpenRequest) async throws -> BinanceReply { try await trade(.open(request)) }
    func add(_ request: BinanceAddRequest) async throws -> BinanceReply { try await trade(.add(request)) }
    func cancel(_ request: BinanceCancelRequest) async throws -> BinanceReply { try await trade(.cancel(request)) }
    func setTp(_ request: BinanceTpRequest) async throws -> BinanceReply { try await trade(.setTp(request)) }
    func close(_ request: BinanceCloseRequest) async throws -> BinanceReply { try await trade(.close(request)) }

    private func trade(_ call: TradeCall) async throws -> BinanceReply {
        trades.append(call)
        let result = tradeAnswer()
        await tradeHold.wait()
        if tradeThrowsCancellation { throw CancellationError() }
        return try result.get()
    }
}

let binanceFailure = ApiError(status: 500, message: "币安服务暂时读不出状态")

/// refusal 是云服务（经 OneBox）按信封回的一次失败；`code` 说明这次操作有没有可能已经执行。
func refusal(_ status: Int, _ code: String, _ message: String) -> ApiError {
    ApiError(status: status, message: message, data: ["code": .string(code)])
}

// MARK: 日历的历史

func makeDay(_ date: String, _ pnl: Double, ratio: Double? = nil) -> BinanceCalendarDay {
    BinanceCalendarDay(date: date, pnl: pnl, ratio: ratio ?? pnl / 1000)
}

func makePeriod(_ label: String, _ pnl: Double, opening: Double = 1000) -> BinancePeriod {
    BinancePeriod(label: label, pnl: pnl, opening: opening, ratio: opening > 0 ? pnl / opening : 0)
}

func makeHistory(
    first: String = "2026-11-01", today: String = "2026-11-24", days: [BinanceCalendarDay] = [],
    months: [BinancePeriod] = [], years: [BinancePeriod] = []
) -> BinanceHistory {
    BinanceHistory(first: first, today: today, days: days, months: months, years: years)
}

/// ScriptedHistoryAPI 是按剧本回答的假的历史接口：能停在半路，也能记下被问了几次。
@MainActor
final class ScriptedHistoryAPI: BinanceHistoryAPI {
    var answer: () -> Result<BinanceHistoryReply, ApiError> = { .success(BinanceHistoryReply(history: makeHistory())) }
    var throwsCancellation = false
    let hold = Hold()
    /// firstCallHold 只拦第一次请求：让第二次先回来，才能验证迟到的旧答案不会盖掉新的。
    let firstCallHold = Hold()

    private(set) var calls = 0

    func history() async throws -> BinanceHistoryReply {
        calls += 1
        let result = answer()
        if calls == 1 { await firstCallHold.wait() }
        await hold.wait()
        if throwsCancellation { throw CancellationError() }
        return try result.get()
    }
}
