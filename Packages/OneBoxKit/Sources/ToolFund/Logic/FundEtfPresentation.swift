import Foundation
import OneBoxCore

/// EtfWinner 是顶部一个奖项的得主块：奖项名、得主（并列的都写）与那个奖项的指标。
public struct EtfWinner: Sendable, Equatable, Identifiable {
    public let award: EtfAward
    public let label: String
    public let names: String
    public let value: String
    public let tone: EtfTone

    public var id: EtfAward { award }
}

/// EtfRow 是一张基金卡片上要写的字：名次、名字、徽标、四个数与净值一行。
public struct EtfRow: Sendable, Equatable, Identifiable {
    public let item: EtfItem
    public let rankText: String
    public let shortName: String
    public let tags: [String]
    public let real: String
    public let growth: String
    public let premium: String
    public let fee: String
    public let realTone: EtfTone
    public let growthTone: EtfTone
    /// navLine 是年末净值到最新净值：「1.9887 → 2.1752」；某一头的净值日与整体不一致时在数后面标出。
    public let navLine: String

    public var id: String { item.code }
}

/// FundEtfPresentation 是纳指 ETF 卡上各处的文字怎么拼，逻辑逐条对应 Web 的 `NasdaqEtf.vue`。
public enum FundEtfPresentation {
    /// metaParts 是标题下一行的几段：起算年份、净值日、行情时间；净值日或行情时间是空的就没有那一段。
    public static func metaParts(_ snapshot: EtfSnapshot) -> [String] {
        var parts = [FundEtfMessages.sinceYearEnd(baseDate: snapshot.baseDate)]
        if !snapshot.navDate.isEmpty {
            parts.append(FundEtfMessages.navDate(FundEtfFormat.shortDate(snapshot.navDate)))
        }
        if !snapshot.quoteTime.isEmpty {
            // 「2026-10-23 16:15:00」取第 6 到第 16 个字符：月日与时分。
            parts.append(FundEtfMessages.quoteTime(String(snapshot.quoteTime.dropFirst(5).prefix(11))))
        }
        return parts
    }

    /// meta 是标题下一行：「2025 年末起 · 净值 10-22 · 行情 10-23 16:15」。
    public static func meta(_ snapshot: EtfSnapshot) -> String {
        metaParts(snapshot).joined(separator: " · ")
    }

    /// hasWarnings 为真表示后端说有部分数据没取到或用了旧值；页面只说「部分数据暂未更新」，不展示原因。
    public static func hasWarnings(_ snapshot: EtfSnapshot) -> Bool {
        !snapshot.warnings.isEmpty
    }

    /// winners 是顶部的得奖块，顺序是含金量、溢价、费率；没有人得奖的奖项不出块。
    public static func winners(_ snapshot: EtfSnapshot) -> [EtfWinner] {
        EtfAward.allCases.compactMap { award in
            let funds = FundEtfFormat.winners(snapshot.items, award: award)
            guard let first = funds.first else { return nil }
            let figure = winnerFigure(award, first)
            return EtfWinner(
                award: award, label: award.label,
                names: funds.map { FundEtfFormat.shortName($0.name) }.joined(separator: "、"),
                value: figure.value, tone: figure.tone)
        }
    }

    /// rows 是按所选排序排好的基金卡片。
    public static func rows(_ snapshot: EtfSnapshot, sort: EtfSortKey) -> [EtfRow] {
        sort.sorted(snapshot.items).map { item in
            EtfRow(
                item: item,
                rankText: item.rank.map(String.init) ?? Format.noFigure,
                shortName: FundEtfFormat.shortName(item.name),
                tags: EtfAward.allCases.filter { item.awards.contains($0) }.map(\.label),
                real: FundEtfFormat.point(item.realPct),
                growth: FundEtfFormat.pct(item.growthPct),
                premium: FundEtfFormat.pct(item.premiumPct),
                fee: FundEtfFormat.fee(item.totalFeePct),
                realTone: FundEtfFormat.tone(item.realPct),
                growthTone: FundEtfFormat.tone(item.growthPct),
                navLine: navLine(item, snapshot))
        }
    }

    /// rowSummary 是读屏软件读一张卡片的整句：名次放在名字后面，数字都带上自己的名字。iOS 独有：Web 的卡片靠位置表达。
    public static func rowSummary(_ row: EtfRow) -> String {
        let rank = row.item.rank.map(FundEtfMessages.rank) ?? FundEtfMessages.unranked
        var parts = [row.shortName, row.item.symbol, rank]
        parts += row.tags
        parts += [
            "\(FundEtfMessages.sortReal) \(row.real)", "\(FundEtfMessages.sortGrowth) \(row.growth)",
            "\(FundEtfMessages.sortPremium) \(row.premium)", "\(FundEtfMessages.sortFee) \(row.fee)", row.navLine,
        ]
        return parts.joined(separator: "，")
    }

    /// winnerSummary 是读屏软件读一个得奖块的整句。iOS 独有：理由同 `rowSummary`。
    public static func winnerSummary(_ winner: EtfWinner) -> String {
        "\(winner.label)，\(winner.names)，\(winner.value)"
    }

    // MARK: 内部

    /// winnerFigure 是得奖块上的指标：含金量带涨跌色，溢价与费率用正文色。并列时写第一名的数。
    private static func winnerFigure(_ award: EtfAward, _ item: EtfItem) -> (value: String, tone: EtfTone) {
        switch award {
        case .bestReal: (FundEtfFormat.point(item.realPct), FundEtfFormat.tone(item.realPct))
        case .lowestPremium: (FundEtfFormat.pct(item.premiumPct), .ink)
        case .lowestFee: (FundEtfFormat.fee(item.totalFeePct), .ink)
        }
    }

    /// navLine 在年末净值与最新净值后面，各自在净值日与整体不一致时标出它自己的日期，免得拿不同日期的净值去比而不自知。
    private static func navLine(_ item: EtfItem, _ snapshot: EtfSnapshot) -> String {
        let base = oddSuffix(item.baseNavDate, expected: snapshot.baseDate)
        let latest = oddSuffix(item.navDate, expected: snapshot.navDate)
        return "\(FundEtfFormat.nav(item.baseNav))\(base) → \(FundEtfFormat.nav(item.nav))\(latest)"
    }

    private static func oddSuffix(_ date: String, expected: String) -> String {
        FundEtfFormat.oddDate(date, expected: expected).map { "（\($0)）" } ?? ""
    }
}
