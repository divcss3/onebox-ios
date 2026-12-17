import Testing

@testable import ToolPlaces

struct VideoRangeLayoutTests {
    private func range(_ start: Double, _ end: Double) -> MatchRange {
        MatchRange(start: start, end: end, score: 0.3)
    }

    @Test("把命中的秒数换成占进度条的比例")
    func segmentsAreRatios() {
        let segments = VideoRangeLayout.segments([range(2, 5), range(8, 10.5)], duration: 12)
        #expect(
            segments == [
                VideoRangeLayout.Segment(start: 2.0 / 12, end: 5.0 / 12),
                VideoRangeLayout.Segment(start: 8.0 / 12, end: 10.5 / 12),
            ])
    }

    @Test("伸出视频两头的部分收回来；收完没有长度的、颠倒的、零长的都略过")
    func segmentsAreClamped() {
        let segments = VideoRangeLayout.segments(
            [range(10, 20), range(-3, 2), range(13, 14), range(5, 3), range(4, 4)], duration: 12)
        #expect(
            segments == [
                VideoRangeLayout.Segment(start: 10.0 / 12, end: 1),
                VideoRangeLayout.Segment(start: 0, end: 2.0 / 12),
            ])
    }

    @Test("视频长度未知（零、负数、不是有限的数）时一段也没有")
    func unknownDuration() {
        let ranges = [range(1, 2)]
        #expect(VideoRangeLayout.segments(ranges, duration: 0).isEmpty)
        #expect(VideoRangeLayout.segments(ranges, duration: -1).isEmpty)
        #expect(VideoRangeLayout.segments(ranges, duration: .nan).isEmpty)
        #expect(VideoRangeLayout.segments(ranges, duration: .infinity).isEmpty)
        #expect(VideoRangeLayout.segments([], duration: 12).isEmpty)
    }

    @Test("播放位置占进度条的比例收在 0 到 1 之间，读不出来的当 0")
    func position() {
        #expect(VideoRangeLayout.position(3, duration: 12) == 0.25)
        #expect(VideoRangeLayout.position(-1, duration: 12) == 0)
        #expect(VideoRangeLayout.position(99, duration: 12) == 1)
        #expect(VideoRangeLayout.position(3, duration: 0) == 0)
        #expect(VideoRangeLayout.position(.nan, duration: 12) == 0)
    }

    @Test("手指按在进度条上的横坐标换成秒数；超出两头收回，条宽为零回到 0")
    func secondsAtX() {
        #expect(VideoRangeLayout.seconds(atX: 50, width: 200, duration: 12) == 3)
        #expect(VideoRangeLayout.seconds(atX: -20, width: 200, duration: 12) == 0)
        #expect(VideoRangeLayout.seconds(atX: 500, width: 200, duration: 12) == 12)
        #expect(VideoRangeLayout.seconds(atX: 50, width: 0, duration: 12) == 0)
        #expect(VideoRangeLayout.seconds(atX: 50, width: 200, duration: 0) == 0)
    }
}
