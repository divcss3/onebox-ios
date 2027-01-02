import Foundation

// 这几个类型的形状抄自后端的 `klines.go`、`cross.go` 与 Web 的 `types.ts`；键都显式写出，不靠命名策略。

/// BinanceKlineInterval 是接口 `interval` 参数的取值，写法是币安的（`3m` 三分钟、`5m` 五分钟、`4h` 四小时、`1d` 一天）。
/// 后端放行的周期比图上能选的四个多：`5m` 只给交易对卡片的小折线图用，下单弹窗的周期选择器只列 `pickerChoices`。
public enum BinanceKlineInterval: String, CaseIterable, Sendable, Hashable {
    case minutes3 = "3m"
    case minutes5 = "5m"
    case minutes15 = "15m"
    case hours4 = "4h"
    case day1 = "1d"

    /// standard 是第一次展开图时看的周期。
    public static let standard = BinanceKlineInterval.minutes15
    /// pickerChoices 是下单弹窗 K 线周期选择器里的四项，与 Web 的 `KLINE_INTERVALS` 一致。
    public static let pickerChoices: [BinanceKlineInterval] = [.minutes3, .minutes15, .hours4, .day1]

    /// label 是周期选择器上的字，写法与币安 App 一致。
    public var label: String {
        switch self {
        case .minutes3: "3分"
        case .minutes5: "5分"
        case .minutes15: "15分"
        case .hours4: "4小时"
        case .day1: "1天"
        }
    }
}

/// BinanceCandle 是一根 K 线。时间是开盘时间（毫秒），按北京时间切日（所以日线在北京时间 0 点开盘）。
public struct BinanceCandle: Sendable, Equatable, Decodable {
    public let openTime: Int64
    public let open: Double
    public let high: Double
    public let low: Double
    public let close: Double
    public let volume: Double
    /// quoteVolume 是成交额（计价币，如 USDT），币安 K 线的第 8 项。
    public let quoteVolume: Double

    public init(
        openTime: Int64, open: Double, high: Double, low: Double, close: Double, volume: Double,
        quoteVolume: Double
    ) {
        self.openTime = openTime
        self.open = open
        self.high = high
        self.low = low
        self.close = close
        self.volume = volume
        self.quoteVolume = quoteVolume
    }

    enum CodingKeys: String, CodingKey {
        case openTime = "t"
        case open = "o"
        case high = "h"
        case low = "l"
        case close = "c"
        case volume = "v"
        case quoteVolume = "qv"
    }

    /// isRising 为真时这根画涨色：收盘不低于开盘（平盘也算涨，和图表库的习惯一致）。
    public var isRising: Bool { close >= open }
}

/// BinanceKlines 是 `GET /api/binance/klines` 的回答：按开盘时间升序，最后一根往往还没收盘；没有数据时是空数组，不是 `null`。
public struct BinanceKlines: Sendable, Equatable, Decodable {
    public let interval: String
    public let candles: [BinanceCandle]

    public init(interval: String, candles: [BinanceCandle]) {
        self.interval = interval
        self.candles = candles
    }

    enum CodingKeys: String, CodingKey {
        case interval
        case candles
    }
}

/// BinanceCrossSubscription 是金叉死叉订阅的周期：空串是没有订阅。后端认得的周期可以比页面能选的多，所以是文字而不是枚举。
public struct BinanceCrossSubscription: Sendable, Equatable, Decodable {
    public let interval: String

    public init(interval: String) { self.interval = interval }

    enum CodingKeys: String, CodingKey {
        case interval
    }
}
