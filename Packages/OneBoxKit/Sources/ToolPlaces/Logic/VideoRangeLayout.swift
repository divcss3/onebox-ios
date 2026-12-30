import Foundation

/// VideoRangeLayout 把搜索命中的时间段与已缓冲的时间段换成占进度条宽度的比例：相符的片段涂成蓝色，已缓冲的涂成稍亮的底色。
enum VideoRangeLayout {
    /// Segment 是进度条上的一段：起止都是 0...1 的比例。
    struct Segment: Equatable {
        let start: Double
        let end: Double
    }

    /// segments 把秒换成比例：落在视频之外的部分收回来，收完长度为零（或时间颠倒）的略过，视频长度未知时一段也没有。
    static func segments(_ ranges: [MatchRange], duration: Double) -> [Segment] {
        guard duration.isFinite, duration > 0 else { return [] }
        return ranges.compactMap { range in
            let start = min(max(range.start / duration, 0), 1)
            let end = min(max(range.end / duration, 0), 1)
            return end > start ? Segment(start: start, end: end) : nil
        }
    }

    /// buffered 把已缓冲的时间段换成比例：收在 0...1、按起点排好并合并重叠或相接的段，零长与算不出来的略过；视频长度未知时一段也没有。
    static func buffered(_ ranges: [ClosedRange<Double>], duration: Double) -> [Segment] {
        guard duration.isFinite, duration > 0 else { return [] }
        let normalized = ranges.compactMap { range -> Segment? in
            guard range.lowerBound.isFinite, range.upperBound.isFinite else { return nil }
            let start = min(max(range.lowerBound / duration, 0), 1)
            let end = min(max(range.upperBound / duration, 0), 1)
            return end > start ? Segment(start: start, end: end) : nil
        }.sorted { $0.start < $1.start }
        var merged: [Segment] = []
        for segment in normalized {
            if let last = merged.last, segment.start <= last.end + 1e-9 {
                merged[merged.count - 1] = Segment(start: last.start, end: max(last.end, segment.end))
            } else {
                merged.append(segment)
            }
        }
        return merged
    }

    /// position 是播放位置占进度条的比例，收在 0...1 里。
    static func position(_ seconds: Double, duration: Double) -> Double {
        guard duration.isFinite, duration > 0, seconds.isFinite else { return 0 }
        return min(max(seconds / duration, 0), 1)
    }

    /// seconds 是手指按在进度条上某个横坐标时对应的秒数；条的宽度为零时回到 0。
    static func seconds(atX x: Double, width: Double, duration: Double) -> Double {
        guard width > 0, duration.isFinite, duration > 0 else { return 0 }
        return min(max(x / width, 0), 1) * duration
    }
}
