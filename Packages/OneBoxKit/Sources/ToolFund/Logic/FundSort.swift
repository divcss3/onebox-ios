import Foundation

/// FundSortField 是持仓能按什么排；原始值就是 Web 存进 `localStorage` 的字段名。
public enum FundSortField: String, Codable, Sendable, CaseIterable, Equatable {
    case value
    case daily
    case totalReturn = "total_return"
}

/// FundSort 是持仓的排序：按哪一项、降序还是升序。对应 Web 的 `sort.ts`。
public struct FundSort: Codable, Sendable, Equatable {
    public var field: FundSortField
    public var desc: Bool

    /// standard 是没存过、或存坏了的时候用的：按市值从大到小。
    public static let standard = FundSort(field: .value, desc: true)

    public init(field: FundSortField, desc: Bool) {
        self.field = field
        self.desc = desc
    }

    /// next 是点了某一项之后的排序：点正在用的那一项在升降序之间切换，点另一项默认降序。
    public func next(_ picked: FundSortField) -> FundSort {
        field == picked ? FundSort(field: picked, desc: !desc) : FundSort(field: picked, desc: true)
    }

    /// sorted 按这个排序排一遍；两只基金这一项相等时按编号，免得每次刷新顺序跳动。
    public func sorted(_ funds: [Fund]) -> [Fund] {
        funds.sorted { a, b in
            let av = value(of: a)
            let bv = value(of: b)
            if av == bv { return a.id < b.id }
            return desc ? av > bv : av < bv
        }
    }

    private func value(of fund: Fund) -> Double {
        switch field {
        case .value: fund.value
        case .daily: fund.daily
        case .totalReturn: fund.totalReturn
        }
    }
}
