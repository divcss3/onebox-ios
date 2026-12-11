import Foundation

/// ClashRate 是两次读数之间的平均速率，字节每秒。
struct ClashRate: Sendable, Equatable {
    let up: Double
    let down: Double

    /// between 用相邻两次读到的累计流量算速率。
    /// 只读到一次、两次读数的时刻不递增、或累计值倒退（内核重启后从头数起）时没法算，返回 nil，页面写破折号；下一次读数就会恢复。
    static func between(_ previous: ClashTraffic?, _ next: ClashTraffic) -> ClashRate? {
        guard let previous else { return nil }
        let seconds = Double(next.at - previous.at) / 1000
        let up = next.uploadTotal - previous.uploadTotal
        let down = next.downloadTotal - previous.downloadTotal
        guard seconds > 0, up >= 0, down >= 0 else { return nil }
        return ClashRate(up: Double(up) / seconds, down: Double(down) / seconds)
    }
}
