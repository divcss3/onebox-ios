import Foundation
import OneBoxCore

// 字段与 Web 的 `modules/binance/types.ts`、后端 `modules/binance`、云服务 `trader/state.go` 逐项一致；
// `CodingKeys` 一律显式写出，不靠键名转换策略。数值都是 JSON 数字（只用于显示）。

/// BinanceSide 是持仓方向：账户是双向持仓，多头与空头各占一张卡片、互相独立。
public enum BinanceSide: String, Sendable, Equatable, Codable, CaseIterable {
    case long
    case short
}

/// BinanceLink 是 OneBox 与云服务之间那条线的状态：`ok` 之外都是有话要说（没配置、地址不对、连不上、回应不对……）。
public struct BinanceLink: Sendable, Equatable, Decodable {
    public let status: String
    public let message: String

    /// ok 是一切正常；别的取值有 `not_configured`、`invalid_config`、`unreachable`、`rejected`、`bad_reply`、`failed`。
    public static let ok = "ok"
    /// notConfigured 与 invalidConfig：地址或密钥刚被改过或清掉，旧地址上读到的东西不能再摆在那里。
    public static let notConfigured = "not_configured"
    public static let invalidConfig = "invalid_config"
    /// failed 是云服务在运行却回了意外的结果，是它那一边的事，改设置帮不上忙。
    public static let failed = "failed"

    public init(status: String, message: String) {
        self.status = status
        self.message = message
    }

    enum CodingKeys: String, CodingKey {
        case status
        case message
    }
}

/// BinanceProblem 是让交易暂时不能进行的原因（没配 Key、协议没签、账户是单向持仓……）。
public struct BinanceProblem: Sendable, Equatable, Decodable {
    public let code: String
    public let message: String

    enum CodingKeys: String, CodingKey {
        case code
        case message
    }
}

/// BinanceMarket 是行情：页面只展示最新成交价。
public struct BinanceMarket: Sendable, Equatable, Decodable {
    public let last: Double

    enum CodingKeys: String, CodingKey {
        case last
    }
}

/// BinanceAccount 是合约账户的 USDT 余额。
public struct BinanceAccount: Sendable, Equatable, Decodable {
    public let wallet: Double
    public let available: Double

    enum CodingKeys: String, CodingKey {
        case wallet
        case available
    }
}

/// BinanceLimits 是下单数量的上限：云服务按 0.1 张给；页面的滑块只用 0.5 张的整数倍，见 `BinanceQuantity`。
public struct BinanceLimits: Sendable, Equatable, Decodable {
    public let maxQty: Double

    enum CodingKeys: String, CodingKey {
        case maxQty = "max_qty"
    }
}

/// BinanceProtect 是止盈单的状态：`working` 已挂出，`missing` 还没挂上（下一轮会挂），`failed` 挂单失败（写原因，会自动重试）。
public struct BinanceProtect: Sendable, Equatable, Decodable {
    public let price: Double
    public let status: String
    public let error: String?

    /// working 是已经挂在交易所；missing 是还没挂上（下一轮会补挂）；failed 是挂单失败，原因在 `error` 里，也会自动重试。
    public static let working = "working"
    public static let missing = "missing"
    public static let failed = "failed"

    enum CodingKeys: String, CodingKey {
        case price
        case status
        case error
    }
}

/// BinancePosition 是一个方向的持仓。`qty` 永远是正数，方向看 `side`。
public struct BinancePosition: Sendable, Equatable, Decodable {
    public let side: BinanceSide
    public let qty: Double
    public let entry: Double
    public let mark: Double
    public let unrealized: Double
    public let liquidation: Double
    /// managed 为假表示这个持仓不是 OneBox 开的：云服务不替它挂止盈单，也不允许在它上面开仓或加仓。
    public let managed: Bool
    /// tpUSD 是整个持仓的止盈目标（美元）；不归云服务管的持仓是 0。
    public let tpUSD: Double
    public let tp: BinanceProtect?

    public init(
        side: BinanceSide, qty: Double, entry: Double, mark: Double, unrealized: Double, liquidation: Double,
        managed: Bool,
        tpUSD: Double, tp: BinanceProtect?
    ) {
        self.side = side
        self.qty = qty
        self.entry = entry
        self.mark = mark
        self.unrealized = unrealized
        self.liquidation = liquidation
        self.managed = managed
        self.tpUSD = tpUSD
        self.tp = tp
    }

    enum CodingKeys: String, CodingKey {
        case side
        case qty
        case entry
        case mark
        case unrealized
        case liquidation
        case managed
        case tpUSD = "tp_usd"
        case tp
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        side = try container.decode(BinanceSide.self, forKey: .side)
        qty = try container.decode(Double.self, forKey: .qty)
        entry = try container.decode(Double.self, forKey: .entry)
        mark = try container.decode(Double.self, forKey: .mark)
        unrealized = try container.decode(Double.self, forKey: .unrealized)
        liquidation = try container.decode(Double.self, forKey: .liquidation)
        managed = try container.decode(Bool.self, forKey: .managed)
        tpUSD = try container.decodeIfPresent(Double.self, forKey: .tpUSD) ?? 0
        tp = try container.decodeIfPresent(BinanceProtect.self, forKey: .tp)
    }
}

/// BinanceEntry 是挂着的开仓或加仓单：`working` 在盘口排队，`verifying` 是币安没有明确回应、云服务正在核实。
public struct BinanceEntry: Sendable, Equatable, Decodable {
    public let side: BinanceSide
    public let qty: Double
    public let filled: Double
    public let price: Double
    public let status: String
    public let ageSec: Int

    /// verifying 是币安没有明确回应这张单，云服务正在向它核实结果。
    public static let verifying = "verifying"

    enum CodingKeys: String, CodingKey {
        case side
        case qty
        case filled
        case price
        case status
        case ageSec = "age_sec"
    }
}

/// BinanceAction 表示一个操作现在能不能做；不能时 `reason` 是给用户看的原因。判断都在云服务那一侧，页面不自己推断。
public struct BinanceAction: Sendable, Equatable, Decodable {
    public let allowed: Bool
    public let reason: String?

    public init(allowed: Bool, reason: String? = nil) {
        self.allowed = allowed
        self.reason = reason
    }

    enum CodingKeys: String, CodingKey {
        case allowed
        case reason
    }
}

/// BinanceActions 是一个方向上五个操作的可用状态。`tp` 与 `close` 在更早的云服务里没有：
/// 缺了 `tp` 就当作不可用，缺了 `close` 时「一键平仓」仍画但禁用并提示升级云服务。
public struct BinanceActions: Sendable, Equatable, Decodable {
    public let open: BinanceAction
    public let add: BinanceAction
    public let cancel: BinanceAction
    public let tp: BinanceAction?
    public let close: BinanceAction?

    public init(
        open: BinanceAction, add: BinanceAction, cancel: BinanceAction, tp: BinanceAction?,
        close: BinanceAction? = nil
    ) {
        self.open = open
        self.add = add
        self.cancel = cancel
        self.tp = tp
        self.close = close
    }

    enum CodingKeys: String, CodingKey {
        case open
        case add
        case cancel
        case tp
        case close
    }
}

extension BinanceActions {
    /// blocked 是五个操作一律停用、并说明原因：数据不是最新的时候不能凭它下单。
    public static func blocked(_ reason: String) -> BinanceActions {
        let action = BinanceAction(allowed: false, reason: reason)
        return BinanceActions(open: action, add: action, cancel: action, tp: action, close: action)
    }
}

/// BinanceSideState 是一个方向（多头或空头）的全部状态：持仓、挂着的单、各个按钮能不能按。
public struct BinanceSideState: Sendable, Equatable, Decodable {
    public let position: BinancePosition?
    public let entry: BinanceEntry?
    public let actions: BinanceActions

    public init(position: BinancePosition?, entry: BinanceEntry?, actions: BinanceActions) {
        self.position = position
        self.entry = entry
        self.actions = actions
    }

    enum CodingKeys: String, CodingKey {
        case position
        case entry
        case actions
    }
}

/// BinanceEvent 是一条事件记录：云服务替用户做了什么都写在这里，`at` 是毫秒时间戳。
public struct BinanceEvent: Sendable, Equatable, Decodable {
    public let at: Int64
    public let message: String

    enum CodingKeys: String, CodingKey {
        case at
        case message
    }
}

/// BinanceState 是云服务回的整份状态，也是它与页面之间的约定。
public struct BinanceState: Sendable, Equatable, Decodable {
    public let symbol: String
    public let leverage: Int
    /// margin 是合约此刻的保证金模式：`cross`（全仓）或 `isolated`（逐仓）；旧版云服务不回，当时它只有逐仓一种。页面不显示它。
    public let margin: String?
    public let serverTime: Int64
    public let observedAt: Int64
    /// stale 为真表示数据已经超过 10 秒没更新（币安连不上或被限流），此时所有操作都被禁用。
    public let stale: Bool
    public let ready: Bool
    public let problem: BinanceProblem?
    public let market: BinanceMarket?
    public let account: BinanceAccount?
    public let limits: BinanceLimits
    public let long: BinanceSideState
    public let short: BinanceSideState
    /// events 是最近发生的事，新的在前；云服务没有事件时回 `null`。页面不再列出它们，字段与 Web 的 `TradeState` 保持一致。
    public let events: [BinanceEvent]

    /// subscript 按方向取各自的状态。
    public subscript(side: BinanceSide) -> BinanceSideState {
        side == .long ? long : short
    }

    public init(
        symbol: String, leverage: Int, margin: String?, serverTime: Int64, observedAt: Int64, stale: Bool, ready: Bool,
        problem: BinanceProblem?, market: BinanceMarket?, account: BinanceAccount?, limits: BinanceLimits,
        long: BinanceSideState, short: BinanceSideState, events: [BinanceEvent]
    ) {
        self.symbol = symbol
        self.leverage = leverage
        self.margin = margin
        self.serverTime = serverTime
        self.observedAt = observedAt
        self.stale = stale
        self.ready = ready
        self.problem = problem
        self.market = market
        self.account = account
        self.limits = limits
        self.long = long
        self.short = short
        self.events = events
    }

    /// blocking 是同一份状态，只是两个方向的操作一律停用：持仓、挂单与行情照旧摆着，表单里填到一半的东西也不会丢。
    public func blocking(reason: String) -> BinanceState {
        let blocked = BinanceActions.blocked(reason)
        return BinanceState(
            symbol: symbol, leverage: leverage, margin: margin, serverTime: serverTime, observedAt: observedAt,
            stale: stale,
            ready: ready, problem: problem, market: market, account: account, limits: limits,
            long: BinanceSideState(position: long.position, entry: long.entry, actions: blocked),
            short: BinanceSideState(position: short.position, entry: short.entry, actions: blocked), events: events)
    }

    enum CodingKeys: String, CodingKey {
        case symbol
        case leverage
        case margin
        case serverTime = "server_time"
        case observedAt = "observed_at"
        case stale
        case ready
        case problem
        case market
        case account
        case limits
        case long
        case short
        case events
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try container.decode(String.self, forKey: .symbol)
        leverage = try container.decode(Int.self, forKey: .leverage)
        margin = try container.decodeIfPresent(String.self, forKey: .margin)
        serverTime = try container.decode(Int64.self, forKey: .serverTime)
        observedAt = try container.decode(Int64.self, forKey: .observedAt)
        stale = try container.decode(Bool.self, forKey: .stale)
        ready = try container.decode(Bool.self, forKey: .ready)
        problem = try container.decodeIfPresent(BinanceProblem.self, forKey: .problem)
        market = try container.decodeIfPresent(BinanceMarket.self, forKey: .market)
        account = try container.decodeIfPresent(BinanceAccount.self, forKey: .account)
        limits = try container.decode(BinanceLimits.self, forKey: .limits)
        long = try container.decode(BinanceSideState.self, forKey: .long)
        short = try container.decode(BinanceSideState.self, forKey: .short)
        events = try container.decodeIfPresent([BinanceEvent].self, forKey: .events) ?? []
    }
}

/// BinancePeriod 是一段时间（今天、本月、今年、累计）的净盈亏与收益率。
public struct BinancePeriod: Sendable, Equatable, Decodable {
    public let label: String
    /// pnl 是净盈亏：已实现盈亏 − 手续费 ± 资金费。
    public let pnl: Double
    /// opening 是期初资金：起始资金加上此前所有净盈亏。
    public let opening: Double
    /// ratio 是收益率 = 净盈亏 / 期初资金，0.0123 表示 1.23%。
    public let ratio: Double

    enum CodingKeys: String, CodingKey {
        case label
        case pnl
        case opening
        case ratio = "return"
    }
}

/// BinanceStats 是本地账本算出的收益统计，和云服务连不连得上无关。
public struct BinanceStats: Sendable, Equatable, Decodable {
    public let startCapital: Double
    public let capital: Double
    public let total: BinancePeriod
    public let today: BinancePeriod
    public let month: BinancePeriod
    public let year: BinancePeriod

    enum CodingKeys: String, CodingKey {
        case startCapital = "start_capital"
        case capital
        case total
        case today
        case month
        case year
    }
}

/// BinanceStateReading 是一次回应里「状态」那一项读出来的样子。
/// 云服务和 OneBox 是分开部署的，先后到达之间云服务可能还是单向持仓的老版本：它回的状态里没有多头和空头两个方向，
/// 页面不认得，也不能照它下单，所以单列一种 `outdated`，不当作解码失败。
public enum BinanceStateReading: Sendable, Equatable {
    /// absent 是回应里没有状态（云服务没配置、连不上……），原因在 `link` 里。
    case absent
    case current(BinanceState)
    case outdated
}

/// BinanceReply 是 `GET /api/binance/state` 与几个下单接口共同的回应：线的状态、云服务的状态、本地账本的统计。
public struct BinanceReply: Sendable, Equatable, Decodable {
    public let link: BinanceLink
    public let state: BinanceStateReading
    public let stats: BinanceStats?

    public init(link: BinanceLink, state: BinanceStateReading, stats: BinanceStats?) {
        self.link = link
        self.state = state
        self.stats = stats
    }

    enum CodingKeys: String, CodingKey {
        case link
        case state
        case stats
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        link = try container.decode(BinanceLink.self, forKey: .link)
        stats = try container.decodeIfPresent(BinanceStats.self, forKey: .stats)
        let raw = try container.decodeIfPresent(JSONValue.self, forKey: .state)
        guard let raw else {
            state = .absent
            return
        }
        // 与 Web 的 `understood`：多头与空头两项都是对象才认得。
        guard case .object = raw["long"], case .object = raw["short"] else {
            state = .outdated
            return
        }
        state = .current(try container.decode(BinanceState.self, forKey: .state))
    }
}
