import Foundation

/// BinanceKlineAxis 是 K 线横轴刻度的抽稀与十字光标纵向价格的换算：纯函数，不碰界面，单元测试守着。
enum BinanceKlineAxis {
    /// ticks 在 `barCount` 根 K 线里均匀挑出最多 `limit` 个刻度，只保留在 `plotWidth` 里摆得下且互不重叠的那些。
    /// 四小时的刻度写着「12-12 16:00」，比分钟的「18:30」宽：手机窄时四个摆不下就退成三个、两个。
    /// 位置与 `ChartGeometry.fraction(of:count:layout: .centered)` 一致：第 index 根占第 index 格的中心 `(index + 0.5) / slots`。
    static func ticks(
        barCount: Int, slots: Int, labelWidths: [Double], plotWidth: Double, gap: Double = 8, limit: Int = 4
    ) -> [Int] {
        guard barCount > 0, slots > 0, plotWidth > 0, limit > 0 else { return [] }
        for shown in stride(from: min(limit, barCount), through: 1, by: -1) {
            let indices = evenlySpaced(barCount: barCount, limit: shown)
            if fits(indices, slots: slots, labelWidths: labelWidths, plotWidth: plotWidth, gap: gap) {
                return indices
            }
        }
        return [0]
    }

    /// crosshairSlot 把绘图区里的横坐标换成跟手的 K 线格子：按 `.centered` 取那一格（与 `ChartGeometry.index` 一致），
    /// 右边留空的几格收在最后一根上，超出两端也收在首尾；一根都没有或量不出宽度时是 nil。
    static func crosshairSlot(atX x: Double, plotWidth: Double, slots: Int, barCount: Int) -> Int? {
        guard barCount > 0, slots > 0, plotWidth > 0, x.isFinite else { return nil }
        let ratio = min(max(x / plotWidth, 0), 1)
        let slot = min(Int((ratio * Double(slots)).rounded(.down)), slots - 1)
        return min(slot, barCount - 1)
    }

    /// price 把绘图区从顶到底的比例换成纵轴价格：0 是最高价、1 是最低价，超出两端收在端点上。
    static func price(atFractionFromTop fraction: Double, in domain: ClosedRange<Double>) -> Double {
        let clamped = min(max(fraction, 0), 1)
        return domain.upperBound - clamped * (domain.upperBound - domain.lowerBound)
    }

    /// fractionFromTop 是价格在纵轴上的位置比例（0 是顶、1 是底），与 `price(atFractionFromTop:in:)` 互为反函数。
    static func fractionFromTop(of price: Double, in domain: ClosedRange<Double>) -> Double {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else { return 0.5 }
        return min(max((domain.upperBound - price) / span, 0), 1)
    }

    /// evenlySpaced 与 `ChartGeometry.tickIndices` 的均匀取法一致：首、尾加中间的等分点。
    private static func evenlySpaced(barCount: Int, limit: Int) -> [Int] {
        guard barCount > 1, limit > 1 else { return [0] }
        let shown = min(barCount, limit)
        var result: [Int] = []
        for slot in 0..<shown {
            let index = Int((Double(slot) * Double(barCount - 1) / Double(shown - 1)).rounded())
            if result.last != index { result.append(index) }
        }
        return result
    }

    /// fits 按首刻度靠左、末刻度靠右、中间刻度居中的摆法，检查每一对相邻标签是否留得出 `gap`。
    private static func fits(
        _ indices: [Int], slots: Int, labelWidths: [Double], plotWidth: Double, gap: Double
    ) -> Bool {
        var frames: [(min: Double, max: Double)] = []
        for (position, index) in indices.enumerated() {
            let width = labelWidths.indices.contains(index) ? labelWidths[index] : 0
            let center = plotWidth * (Double(index) + 0.5) / Double(slots)
            let frame: (min: Double, max: Double)
            if indices.count > 1 && position == 0 {
                frame = (center, center + width)
            } else if indices.count > 1 && position == indices.count - 1 {
                frame = (center - width, center)
            } else {
                frame = (center - width / 2, center + width / 2)
            }
            frames.append(frame)
        }
        guard let first = frames.first, let last = frames.last else { return false }
        guard first.min >= 0, last.max <= plotWidth else { return false }
        for index in 1..<frames.count where frames[index].min - frames[index - 1].max < gap {
            return false
        }
        return true
    }
}
