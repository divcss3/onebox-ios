import Foundation

/// EtfSortKey 是纳指 ETF 卡片的四种排序，顺序与 Web 的 `etfSort.ts` 一致，默认按含金量。
public enum EtfSortKey: String, CaseIterable, Sendable, Hashable {
    case real, growth, premium, fee

    public var title: String {
        switch self {
        case .real: FundEtfMessages.sortReal
        case .growth: FundEtfMessages.sortGrowth
        case .premium: FundEtfMessages.sortPremium
        case .fee: FundEtfMessages.sortFee
        }
    }

    /// 每种排序取哪个字段、哪一端在前：都从「对买入的人更有利」的一端开始。
    private var field: KeyPath<EtfItem, Double?> {
        switch self {
        case .real: \.realPct
        case .growth: \.growthPct
        case .premium: \.premiumPct
        case .fee: \.totalFeePct
        }
    }

    /// descending 为真是从大到小：含金量与增长越高越好；溢价与费率越低越好。
    private var descending: Bool {
        switch self {
        case .real, .growth: true
        case .premium, .fee: false
        }
    }

    /// sorted 按这种排序排好；缺数据的基金始终排在最后，数值相同时保持原有顺序。不改动传入的数组。
    public func sorted(_ items: [EtfItem]) -> [EtfItem] {
        items.enumerated()
            .sorted { a, b in
                switch (a.element[keyPath: field], b.element[keyPath: field]) {
                case (nil, nil): return a.offset < b.offset
                case (nil, _): return false
                case (_, nil): return true
                case (let va?, let vb?):
                    if va == vb { return a.offset < b.offset }
                    return descending ? va > vb : va < vb
                }
            }
            .map(\.element)
    }
}
