import Foundation

// 本文件是 `GET /api/fund/etf` 的线上形状，字段与 Web `types.ts`、后端 `api_types.go` 逐项一致，`CodingKeys` 都显式写出。

/// EtfAward 是三个奖项；声明顺序就是页面顶部三块的顺序。
public enum EtfAward: String, CaseIterable, Sendable {
    case bestReal = "best_real"
    case lowestPremium = "lowest_premium"
    case lowestFee = "lowest_fee"
}

/// EtfItem 是一只场内纳指 ETF 的对比结果；上游取不到的数是 nil。
/// 所有 `*Pct` 是百分数，`realPct`（含金量）的单位是百分点。
public struct EtfItem: Sendable, Equatable, Identifiable {
    public let code: String
    /// symbol 是带交易所后缀的代码，如 `159501.SZ`。
    public let symbol: String
    public let name: String
    /// baseNav 与 navDate 系列：年末净值与最新净值各自带着自己的净值日；个别基金的净值日可能与整体不一致。
    public let baseNav: Double?
    public let baseNavDate: String
    public let nav: Double?
    public let navDate: String
    public let price: Double?
    public let iopv: Double?
    public let quoteTime: String
    public let growthPct: Double?
    public let premiumPct: Double?
    public let realPct: Double?
    public let mgmtFeePct: Double?
    public let custodyFeePct: Double?
    public let totalFeePct: Double?
    /// rank 是按含金量从高到低的名次；缺含金量的基金不参与排名，是 nil。
    public let rank: Int?
    /// awards 是这只基金拿到的奖项；并列时几只基金都有。
    public let awards: [EtfAward]

    public var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code, symbol, name
        case baseNav = "base_nav"
        case baseNavDate = "base_nav_date"
        case nav
        case navDate = "nav_date"
        case price, iopv
        case quoteTime = "quote_time"
        case growthPct = "growth_pct"
        case premiumPct = "premium_pct"
        case realPct = "real_pct"
        case mgmtFeePct = "mgmt_fee_pct"
        case custodyFeePct = "custody_fee_pct"
        case totalFeePct = "total_fee_pct"
        case rank, awards
    }
}

// 解码写在扩展里，类型本身才保留自动生成的逐字段初始化（测试里造样例要用）。
extension EtfItem: Decodable {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(String.self, forKey: .code)
        symbol = try c.decode(String.self, forKey: .symbol)
        name = try c.decode(String.self, forKey: .name)
        baseNav = try c.decodeIfPresent(Double.self, forKey: .baseNav)
        baseNavDate = try c.decode(String.self, forKey: .baseNavDate)
        nav = try c.decodeIfPresent(Double.self, forKey: .nav)
        navDate = try c.decode(String.self, forKey: .navDate)
        price = try c.decodeIfPresent(Double.self, forKey: .price)
        iopv = try c.decodeIfPresent(Double.self, forKey: .iopv)
        quoteTime = try c.decode(String.self, forKey: .quoteTime)
        growthPct = try c.decodeIfPresent(Double.self, forKey: .growthPct)
        premiumPct = try c.decodeIfPresent(Double.self, forKey: .premiumPct)
        realPct = try c.decodeIfPresent(Double.self, forKey: .realPct)
        mgmtFeePct = try c.decodeIfPresent(Double.self, forKey: .mgmtFeePct)
        custodyFeePct = try c.decodeIfPresent(Double.self, forKey: .custodyFeePct)
        totalFeePct = try c.decodeIfPresent(Double.self, forKey: .totalFeePct)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank)
        // 服务器将来加了新奖项，旧版本不认识的直接略过：多出来的字不该让整块读不出来。
        awards = try c.decode([String].self, forKey: .awards).compactMap(EtfAward.init(rawValue:))
    }
}

/// EtfSnapshot 是一次完整的对比结果。
public struct EtfSnapshot: Sendable, Equatable {
    public let generatedAt: String
    /// baseDate 是增长率的起点，上一年最后一个有净值的日子。
    public let baseDate: String
    /// navDate 是各基金里最晚的净值日；quoteTime 是各基金里最晚的行情时间（`yyyy-MM-dd HH:mm:ss`）。
    public let navDate: String
    public let quoteTime: String
    public let items: [EtfItem]
    /// warnings 记录本次哪些上游数据没取到或用了旧值；页面只告诉用户「部分数据暂未更新」，不展示内容。
    public let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case generatedAt = "generated_at"
        case baseDate = "base_date"
        case navDate = "nav_date"
        case quoteTime = "quote_time"
        case items, warnings
    }
}

extension EtfSnapshot: Decodable {}
