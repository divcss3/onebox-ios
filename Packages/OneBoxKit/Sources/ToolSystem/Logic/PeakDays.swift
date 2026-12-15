import Foundation

/// PeakDays 读写高峰日字符串，与 Web `peakDays.ts` 及后端 `parsePeakDays` 一致。
public enum PeakDays {
    /// 周一到周日的展示文案，与高峰日胶囊一致。
    public static let labels = ["一", "二", "三", "四", "五", "六", "日"]

    /// parse 把目录里的高峰日字符串读成选中的星期（1 是周一，7 是周日）。
    public static func parse(_ text: String) -> Set<Int> {
        var selected = Set<Int>()
        let compact = text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard !compact.isEmpty else { return selected }
        for part in compact.split(separator: ",") where !part.isEmpty {
            let piece = String(part)
            if let dash = piece.firstIndex(of: "-") {
                let from = Int(piece[..<dash]) ?? Int.max
                let to = Int(piece[piece.index(after: dash)...]) ?? Int.min
                guard from >= 1, to <= 7, from <= to else { continue }
                for day in from...to { selected.insert(day) }
            } else if let day = Int(piece), (1...7).contains(day) {
                selected.insert(day)
            }
        }
        return selected
    }

    /// format 把选中的星期写成最短字符串（连续段合并为 a-b）。
    public static func format(_ selected: Set<Int>) -> String {
        let days = selected.filter { (1...7).contains($0) }.sorted()
        guard !days.isEmpty else { return "" }
        var parts: [String] = []
        var start = days[0]
        var end = start
        for index in 1..<days.count {
            let day = days[index]
            if day == end + 1 {
                end = day
                continue
            }
            parts.append(start == end ? String(start) : "\(start)-\(end)")
            start = day
            end = day
        }
        parts.append(start == end ? String(start) : "\(start)-\(end)")
        return parts.joined(separator: ",")
    }
}
