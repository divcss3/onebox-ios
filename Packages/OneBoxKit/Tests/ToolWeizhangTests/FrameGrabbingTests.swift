import Foundation
import Testing

@testable import ToolWeizhang

/// 一块 RGBA 像素：每个像素的灰度由 `grey(i)` 给出。
private func pixels(_ count: Int, _ grey: (Int) -> UInt8) -> [UInt8] {
    (0..<count).flatMap { index in
        let value = grey(index)
        return [value, value, value, 255]
    }
}

/// 这些用例对应 Web `frame.test.ts` 里不依赖浏览器的部分：亮度统计、什么算纯色、JPEG 压到多大、取哪一帧。
struct FrameMathTests {
    @Test("纯色画面没有反差，不管多亮")
    func findsNoContrastInAFlatPicture() {
        for grey in [0, 40, 128, 255] {
            let stats = FrameMath.measure(rgba: pixels(100) { _ in UInt8(grey) })

            #expect(abs(stats.mean - Double(grey)) < 1e-6)
            #expect(abs(stats.deviation) < 1e-6)
        }
    }

    @Test("绿色比蓝色重：人眼就是这样看亮度的")
    func weighsGreenMoreThanBlue() {
        let green = FrameMath.measure(rgba: [0, 255, 0, 255])
        let blue = FrameMath.measure(rgba: [0, 0, 255, 255])

        #expect(green.mean > blue.mean)
    }

    @Test("量出明暗之间的差距")
    func measuresTheSpread() {
        let stats = FrameMath.measure(rgba: pixels(100) { $0 % 2 == 0 ? 0 : 200 })

        #expect(abs(stats.mean - 100) < 1e-6)
        #expect(abs(stats.deviation - 100) < 1e-6)
    }

    @Test("空画面没什么可说的")
    func hasNothingToSayAboutAnEmptyPicture() {
        #expect(FrameMath.measure(rgba: []) == FrameStats(mean: 0, deviation: 0))
    }

    @Test("黑的、灰的、绿的画面都是纯色：什么也读不出来")
    func rejectsFlatFrames() {
        #expect(FrameMath.isFlat(FrameMath.measure(rgba: pixels(2304) { _ in 0 })))
        #expect(FrameMath.isFlat(FrameMath.measure(rgba: pixels(2304) { _ in 127 })))
        #expect(FrameMath.isFlat(FrameMath.measure(rgba: (0..<2304).flatMap { _ in [0, 255, 0, 255] as [UInt8] })))
    }

    @Test("夜里的画面只有白色的时间水印在发光，也要留下")
    func keepsANightFrame() {
        // 2304 个像素里 3% 是白色文字，其余是黑的：平均亮度只有 7，但反差足够。
        let night = FrameMath.measure(rgba: pixels(2304) { $0 % 33 == 0 ? 255 : 0 })

        #expect(night.mean < 10)
        #expect(!FrameMath.isFlat(night))
    }

    @Test("普通的画面留下")
    func keepsAnOrdinaryPicture() {
        #expect(!FrameMath.isFlat(FrameMath.measure(rgba: pixels(2304) { UInt8(($0 * 37) % 256) })))
    }
}

struct JPEGLadderTests {
    private static let mebibyte = 1024 * 1024

    /// recording 按画质给出预先说好的大小，并记下被问过哪些画质。
    private func run(_ sizes: [Double: Int]) throws -> (data: Data, qualities: [Double]) {
        var qualities: [Double] = []
        let data = try JPEGLadder.encode { quality in
            qualities.append(quality)
            return Data(count: sizes[quality] ?? 1)
        }
        return (data, qualities)
    }

    @Test("图够小就用最高画质")
    func keepsTheBestQualityWhenSmallEnough() throws {
        let result = try run([0.92: 2 * Self.mebibyte])

        #expect(result.qualities == [0.92])
        #expect(result.data.count == 2 * Self.mebibyte)
    }

    @Test("一档档往下降，直到服务器肯收")
    func stepsDownUntilItFits() throws {
        let result = try run([0.92: 9 * Self.mebibyte, 0.85: 8 * Self.mebibyte, 0.75: 6 * Self.mebibyte])

        #expect(result.qualities == [0.92, 0.85, 0.75])
        #expect(result.data.count == 6 * Self.mebibyte)
    }

    @Test("降到最低一档仍然太大也不再往下")
    func stopsAtTheLowestQuality() throws {
        let big = 20 * Self.mebibyte
        let result = try run([0.92: big, 0.85: big, 0.75: big, 0.6: big])

        #expect(result.qualities == [0.92, 0.85, 0.75, 0.6])
        #expect(result.data.count == big)
    }

    @Test("上限比服务器收的 12 MiB 低得多")
    func keepsWellUnderTheServerLimit() {
        #expect(JPEGLadder.maxBytes == 7.5 * Double(Self.mebibyte))
    }

    @Test("编码失败就失败，不吞掉")
    func propagatesEncodingFailure() {
        #expect(throws: FrameError.encodeFailed) {
            _ = try JPEGLadder.encode { _ in throw FrameError.encodeFailed }
        }
    }
}

/// FakeFrameSource 是假的视频：每个时刻的画面反差由 `deviations` 给出；记下哪些时刻被取过、哪些被真的编码了。
private final class FakeFrameSource: FrameSource {
    let duration: Double
    private let deviations: [Double: Double]
    private let failingAt: Double?
    private(set) var sampled: [Double] = []
    private(set) var captured: [Double] = []

    init(duration: Double, deviations: [Double: Double], failingAt: Double? = nil) {
        self.duration = duration
        self.deviations = deviations
        self.failingAt = failingAt
    }

    func sample(at time: Double) async throws -> SampledFrame {
        sampled.append(time)
        if time == failingAt { throw FrameError.seekFailed }
        return SampledFrame(
            stats: FrameStats(mean: 100, deviation: deviations[time] ?? 0),
            capture: {
                self.captured.append(time)
                return CapturedFrame(jpeg: Data([1]), time: time, width: 320, height: 180)
            })
    }
}

struct FirstFrameTests {
    @Test("第 0 帧有内容就用它，不再往后看")
    func takesTheFirstFrameWhenItHasContent() async throws {
        let source = FakeFrameSource(duration: 60, deviations: [0: 40])

        let frame = try await FirstFrame.grab(from: source)

        #expect(frame.time == 0)
        #expect(source.sampled == [0])
    }

    @Test("第 0 帧是黑的就往后挪，取第一个有内容的")
    func movesOnWhenTheFirstFrameIsBlank() async throws {
        let source = FakeFrameSource(duration: 60, deviations: [0: 0, 0.25: 1, 0.5: 30, 1: 50])

        let frame = try await FirstFrame.grab(from: source)

        #expect(frame.time == 0.5)
        #expect(source.sampled == [0, 0.25, 0.5])
        // 没选中的候选不编码：每个都编一遍 JPEG 是浪费。
        #expect(source.captured == [0.5])
    }

    @Test("几个时刻都是纯色就取反差最大的那个")
    func takesTheBestOfAllFlatFrames() async throws {
        let source = FakeFrameSource(duration: 60, deviations: [0: 0.5, 0.25: 2.5, 0.5: 1, 1: 2])

        let frame = try await FirstFrame.grab(from: source)

        #expect(frame.time == 0.25)
        #expect(source.sampled == [0, 0.25, 0.5, 1])
        #expect(source.captured == [0.25])
    }

    @Test("很短的视频不取比它还长的时刻")
    func skipsTimesBeyondAShortVideo() async throws {
        let source = FakeFrameSource(duration: 0.3, deviations: [:])

        _ = try await FirstFrame.grab(from: source)

        #expect(source.sampled == [0, 0.25])
    }

    @Test("取帧失败就把失败交出去")
    func propagatesSeekFailure() async {
        let source = FakeFrameSource(duration: 60, deviations: [:], failingAt: 0.25)

        await #expect(throws: FrameError.seekFailed) { _ = try await FirstFrame.grab(from: source) }
    }
}
