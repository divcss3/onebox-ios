import Foundation

/// BinancePairOrder 是交易对排序的纯计算：拖动后的本地顺序与服务端回包合并都走这里，界面与视图模型不各算一遍。
public enum BinancePairOrder {
    /// move 按 List 的 onMove 口径挪动：toOffset 是挪动前的位置，被挪走的项在它前面的要扣掉。
    public static func move(fromOffsets: IndexSet, toOffset: Int, in pairs: [BinancePair]) -> [BinancePair] {
        let valid = fromOffsets.filter { $0 >= 0 && $0 < pairs.count }
        guard !valid.isEmpty else { return pairs }
        let moving = valid.sorted().map { pairs[$0] }
        let removedBefore = valid.filter { $0 < toOffset }.count
        var remaining = pairs.enumerated().filter { !valid.contains($0.offset) }.map { $0.element }
        let insertion = max(0, min(remaining.count, toOffset - removedBefore))
        remaining.insert(contentsOf: moving, at: insertion)
        return remaining
    }

    /// ordered 按给定的交易对顺序排；不在名单里的（别处刚加的）按原顺序接在后面，已删掉的自然消失。
    public static func ordered(_ pairs: [BinancePair], symbols: [String]) -> [BinancePair] {
        var remaining: [String: BinancePair] = [:]
        for pair in pairs {
            remaining[pair.symbol] = pair
        }
        var out: [BinancePair] = []
        for symbol in symbols {
            guard let pair = remaining.removeValue(forKey: symbol) else { continue }
            out.append(pair)
        }
        for pair in pairs where remaining.removeValue(forKey: pair.symbol) != nil {
            out.append(pair)
        }
        return out
    }
}
