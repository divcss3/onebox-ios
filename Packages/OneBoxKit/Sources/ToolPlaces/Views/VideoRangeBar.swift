import OneBoxDesign
import SwiftUI

/// VideoRangeBar 是视频进度条的画面：一条细底，已缓冲的时间段是稍亮的底色，与搜索相符的时间段涂成蓝色（强调色），
/// 播放页里再多一枚当前位置的圆点。
/// 它只画，不接触摸：拖动进度的手势在播放页里（`PlayerScrubber`），所以它放在缩略图角上、详情页的进度条上都行。
struct VideoRangeBar: View {
    let duration: Double
    let ranges: [MatchRange]
    /// position 是播放到的秒数；不画圆点时是 nil。
    var position: Double?
    /// buffered 是系统播放器已缓冲到的时间段（秒）；不传就没有底色。
    var buffered: [ClosedRange<Double>] = []

    /// dotDiameter 是圆点的直径：比条粗得多，手指才看得见按在哪里。
    private static let dotDiameter: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let bufferedSegments = VideoRangeLayout.buffered(buffered, duration: duration)
            ZStack(alignment: .leading) {
                Capsule().fill(.shade.opacity(0.28))
                ForEach(Array(bufferedSegments.enumerated()), id: \.offset) { _, segment in
                    Capsule()
                        .fill(.shade.opacity(0.55))
                        .frame(width: width * (segment.end - segment.start))
                        .offset(x: width * segment.start)
                }
                ForEach(Array(VideoRangeLayout.segments(ranges, duration: duration).enumerated()), id: \.offset) {
                    _, segment in
                    // 很短的片段也要看得见：至少画一个条高那么宽。
                    Capsule()
                        .fill(Token.accent)
                        .frame(width: max(width * (segment.end - segment.start), proxy.size.height))
                        .offset(x: width * segment.start)
                }
                if let position {
                    Circle()
                        .fill(.shade)
                        .frame(width: Self.dotDiameter, height: Self.dotDiameter)
                        .elevation(PlacesElevation.marker)
                        .offset(
                            x: width * VideoRangeLayout.position(position, duration: duration) - Self.dotDiameter / 2)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
