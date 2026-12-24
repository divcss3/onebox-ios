import Foundation

/// BinancePairList 是交易对列表的折叠口径：默认最多露出前四个，其余要展开；长按拖动排序时自动展开全部。
enum BinancePairList {
    /// collapsedCount 是默认露出的交易对个数。
    static let collapsedCount = 4

    /// visible 返回当前应该显示的交易对：展开或不足四个时全部显示，否则只显示前四个。
    static func visible(_ pairs: [BinancePair], expanded: Bool) -> [BinancePair] {
        expanded || pairs.count <= collapsedCount ? pairs : Array(pairs.prefix(collapsedCount))
    }

    /// remaining 是折叠后还藏着的交易对个数；少于等于四个时为 0。
    static func remaining(_ pairs: [BinancePair]) -> Int {
        max(0, pairs.count - collapsedCount)
    }
}
