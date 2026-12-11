import Foundation

/// HistoryKey 是历史曲线上可以画的指标，与 `HistoryPoint` 除 `t` 外的字段一一对应。
public enum HistoryKey: Sendable, CaseIterable, Equatable {
    case cpu, user, system, mem, cache, swap, rx, tx, diskRead, diskWrite, load1

    public func value(in point: HistoryPoint) -> Double {
        switch self {
        case .cpu: point.cpu
        case .user: point.user
        case .system: point.system
        case .mem: point.mem
        case .cache: point.cache
        case .swap: point.swap
        case .rx: point.rx
        case .tx: point.tx
        case .diskRead: point.diskRead
        case .diskWrite: point.diskWrite
        case .load1: point.load1
        }
    }
}

/// Series 是历史曲线的取数与对齐，逐条对应 Web 的 `series.ts`。
public enum Series {
    /// timeGrid 是横轴的时间格：以服务器此刻为右端，向左每格一个步长，铺满整个范围。
    /// 格子由客户端按「步长 × 个数」生成，而不是只列出收到的点：采集不足、采样中断都会在曲线上留出空白，不会被一条直线连起来。
    /// 右端按步长对齐，与服务器给时间桶对齐的方式一致，点才能落进格子。
    public static func timeGrid(now: Int, step: Int, seconds: Int) -> [Int] {
        guard step > 0 else { return [] }
        let count = max(1, roundHalfUp(Double(seconds) / Double(step)))
        let end = now - now % step
        return (0..<count).map { end - (count - 1 - $0) * step }
    }

    /// merge 把增量并进已有的点：只收比最后一个点更新的（`since` 之后服务器偶尔会重发边界上的点），
    /// 并丢掉 `cutoff`（含）之前、已经滑出窗口的。没有任何变化时原样交回，调用方比较一下就知道不用重画。
    public static func merge(existing: [HistoryPoint], incoming: [HistoryPoint], cutoff: Int) -> [HistoryPoint] {
        let lastTime = existing.last?.t ?? Int.min
        let fresh = incoming.filter { $0.t > lastTime && $0.t > cutoff }
        let kept: [HistoryPoint]
        if let keep = existing.firstIndex(where: { $0.t > cutoff }) {
            kept = Array(existing[keep...])
        } else {
            kept = []
        }
        if fresh.isEmpty, kept.count == existing.count { return existing }
        return kept + fresh
    }

    /// align 把点放进时间格，没有点的格子是 nil；格外的点丢弃，略微偏离格子的点吸附到最近的一格，后到的覆盖先到的。
    public static func align(grid: [Int], points: [HistoryPoint]) -> [HistoryPoint?] {
        var rows = [HistoryPoint?](repeating: nil, count: grid.count)
        guard let first = grid.first else { return rows }
        // 只有一格时没有步长可言：落在这一格上的点才算。
        let step = grid.count > 1 ? grid[1] - first : 1
        for point in points {
            let ratio = Double(point.t - first) / Double(step)
            // 步长是 0 时比值是无穷或 NaN，转成整数会崩；离格子远到这个地步的点哪一格也不属于。
            guard abs(ratio) < 1e15 else { continue }
            let slot = roundHalfUp(ratio)
            if slot >= 0, slot < rows.count { rows[slot] = point }
        }
        return rows
    }

    /// pluck 取出每一格里的某个指标；没有点的格子保持 nil。
    public static func pluck(_ rows: [HistoryPoint?], _ key: HistoryKey) -> [Double?] {
        rows.map { $0.map { key.value(in: $0) } }
    }

    /// lastValue 是最新的一个读数；一个都没有时为 nil。
    public static func lastValue(_ data: [Double?]) -> Double? {
        data.last(where: { $0 != nil }) ?? nil
    }

    /// roundHalfUp 与 JavaScript 的 `Math.round` 一致：恰在正中间时往大的取（-0.5 得 0，不是 -1）。
    private static func roundHalfUp(_ value: Double) -> Int {
        Int((value + 0.5).rounded(.down))
    }
}
