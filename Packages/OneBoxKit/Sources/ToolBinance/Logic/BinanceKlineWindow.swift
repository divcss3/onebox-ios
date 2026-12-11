import Foundation

/// BinanceKlineWindow 是图上看的那一段：第一次摆放是最近 60 根铺满图、右边留 3 格的空（与 Web 的 `VISIBLE_BARS`、`RIGHT_BARS` 一致），
/// 之后的位置归读图的人（横向拖动往回翻）。格数固定，翻到哪里每根 K 线的宽度都不变。
///
/// 格子是图的横轴单位：第 `k` 格画 `range` 里的第 `k` 根。贴着最新时最后几格是空的，往回翻之后它们逐渐被更新的 K 线填上，
/// 所以翻动时 K 线只是平移，不会在某一刻突然变宽或变窄。
struct BinanceKlineWindow: Equatable {
    /// visibleBars 是一屏的 K 线根数；rightPadSlots 是贴着最新时右边留的空格数。
    static let visibleBars = 60
    static let rightPadSlots = 3

    /// total 是手上一共有多少根 K 线。
    let total: Int
    /// offset 是往回翻了多少根；0 是贴着最新。给的值会被收进能翻到的范围里。
    let offset: Int

    init(total: Int, offset: Int) {
        self.total = max(total, 0)
        self.offset = min(max(offset, 0), Self.maxOffset(total: total))
    }

    /// maxOffset 是最多能往回翻多少根：翻到最早的一根贴着左边为止；不足一屏时翻不动。
    static func maxOffset(total: Int) -> Int {
        max(total - visibleBars, 0)
    }

    /// slots 是图的格数：看得到的 K 线加右边留的空；一根都没有时没有图，是 0。
    var slots: Int {
        total == 0 ? 0 : min(Self.visibleBars, total) + Self.rightPadSlots
    }

    /// range 是画出来的 K 线在整段里的下标；第 0 格画 `range.lowerBound`。
    var range: Range<Int> {
        guard total > 0 else { return 0..<0 }
        let end = total - offset + Self.rightPadSlots
        let start = max(end - slots, 0)
        return start..<min(end, total)
    }

    /// anchoredOffset 是新读到 `next` 之后该用的 `offset`：往回翻着看的时候，右边缘的那根 K 线要仍在右边缘，
    /// 新来的 K 线不能把读到一半的图推走；贴着最新的（`offset` 为 0）继续跟着最新。
    /// 右边缘那根不在新数据里（整段重读、早已不在了）就保持原来的数，再收进范围。
    static func anchoredOffset(_ offset: Int, from old: [BinanceCandle], to next: [BinanceCandle]) -> Int {
        let clamped = min(max(offset, 0), maxOffset(total: next.count))
        guard offset > 0, old.indices.contains(old.count - 1 - offset) else { return clamped }
        let anchor = old[old.count - 1 - offset].openTime
        guard let index = next.lastIndex(where: { $0.openTime == anchor }) else { return clamped }
        return min(max(next.count - 1 - index, 0), maxOffset(total: next.count))
    }
}
