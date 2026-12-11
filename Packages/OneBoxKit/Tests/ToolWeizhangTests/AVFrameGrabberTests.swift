import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import OneBoxTestSupport
import Testing

@testable import ToolWeizhang

/// 这些用例用真的 AVFoundation 解一段几 KB 的示例视频（`Fixtures/weizhang/sample-drive.mp4`，320×180、2 秒：
/// 前 0.4 秒是纯黑，之后是一张画着假水印的图）。纯逻辑的部分在 `FrameGrabbingTests` 里用假画面测，
/// 这里只证明这套逻辑接到系统的解码器之后仍然成立：往后挪过黑的开头、方向与尺寸对、JPEG 是真的 JPEG。
struct AVFrameGrabberTests {
    private func sampleURL() throws -> URL {
        try Fixture.url("weizhang/sample-drive.mp4")
    }

    @Test("跳过纯黑的开头，取到有内容的那一帧")
    func skipsTheBlackLeadIn() async throws {
        let frame = try await AVFrameGrabber().firstFrame(of: sampleURL())

        // 0、0.25 秒都是黑的，0.5 秒才是水印图。
        #expect(abs(frame.time - 0.5) < 0.05)
        #expect(frame.width == 320)
        #expect(frame.height == 180)
        let image = try #require(Self.decode(frame.jpeg))
        #expect(image.width == 320)
        #expect(image.height == 180)
        #expect(!FrameMath.isFlat(ImageEncoding.measure(image)))
    }

    @Test("取出来的是真的 JPEG，没有超过服务器肯收的大小")
    func producesARealJPEG() async throws {
        let frame = try await AVFrameGrabber().firstFrame(of: sampleURL())

        #expect(frame.jpeg.prefix(2) == Data([0xFF, 0xD8]))
        #expect(frame.jpeg.suffix(2) == Data([0xFF, 0xD9]))
        #expect(Double(frame.jpeg.count) <= JPEGLadder.maxBytes)
    }

    @Test("截取：取指定时刻的那一帧，尺寸是原始的")
    func capturesTheFrameAtTheTimeAsked() async throws {
        let frame = try await AVFrameGrabber().frame(of: sampleURL(), at: 1.0)

        #expect(abs(frame.time - 1.0) < 0.05)
        #expect(frame.width == 320)
        #expect(frame.height == 180)
        let image = try #require(Self.decode(frame.jpeg))
        #expect(!FrameMath.isFlat(ImageEncoding.measure(image)))
    }

    @Test("截取：用户停在纯黑的那一刻就取纯黑的，不替他挑有内容的")
    func capturesAFlatFrameWhenThatIsWhatTheUserStoppedAt() async throws {
        let frame = try await AVFrameGrabber().frame(of: sampleURL(), at: 0.1)

        let image = try #require(Self.decode(frame.jpeg))
        #expect(FrameMath.isFlat(ImageEncoding.measure(image)))
    }

    @Test("截取：时刻在视频之外就取最靠近的那一帧，包括停在最末尾时的最后一帧")
    func clampsTheTimeToTheVideo() async throws {
        let url = try sampleURL()

        let last = try await AVFrameGrabber().frame(of: url, at: 99)
        let first = try await AVFrameGrabber().frame(of: url, at: -5)

        #expect(last.time > 1.9 && last.time < 2.01)
        #expect(first.time == 0)
    }

    @Test("截取：不是视频的文件说打不开")
    func explainsAFileThatCannotBeCaptured() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")

        let error = await #expect(throws: FrameError.self) {
            _ = try await AVFrameGrabber().frame(of: url, at: 1)
        }

        #expect(error?.userMessage.hasPrefix(WeizhangMessages.videoUnreadable) == true)
    }

    @Test("不是视频的文件说打不开，并带上系统错误码")
    func explainsAFileThatIsNotAVideo() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("not-a-video.mp4")
        try Data("这不是视频".utf8).write(to: url)

        let error = await #expect(throws: FrameError.self) { _ = try await AVFrameGrabber().firstFrame(of: url) }

        let message = try #require(error?.userMessage)
        #expect(message.hasPrefix(WeizhangMessages.videoUnreadable))
        #expect(message.contains("系统错误码"))
    }

    @Test("文件不存在也说打不开，不崩")
    func explainsAMissingFile() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")

        let error = await #expect(throws: FrameError.self) { _ = try await AVFrameGrabber().firstFrame(of: url) }

        #expect(error?.userMessage.hasPrefix(WeizhangMessages.videoUnreadable) == true)
    }

    @Test("取帧的任务被取消时抛取消，不当成视频坏了")
    func passesCancellationThrough() async throws {
        let url = try sampleURL()
        let task = Task { try await AVFrameGrabber().firstFrame(of: url) }
        task.cancel()

        do {
            _ = try await task.value
            // 来得及在取消前做完也是正常的：这个视频只有几 KB。
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test("用能响应取消的方式限时：到点就取消并报错")
    func withDeadlineGivesUpWhenTheWorkIsTooSlow() async {
        let error = await #expect(throws: FrameError.self) {
            try await withDeadline(.milliseconds(50), failure: FrameError.seekFailed) {
                try await Task.sleep(for: .seconds(60))
                return 1
            }
        }

        #expect(error == .seekFailed)
    }

    @Test("来得及做完就给结果")
    func withDeadlineReturnsTheResult() async throws {
        let value = try await withDeadline(.seconds(30), failure: FrameError.seekFailed) { 42 }

        #expect(value == 42)
    }

    /// decode 把 JPEG 读回图，用来核对尺寸。
    private static func decode(_ jpeg: Data) -> CGImage? {
        CGImageSourceCreateWithData(jpeg as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}

struct ImageEncodingTests {
    /// image 画一张纯色或有图案的图。
    private func image(patterned: Bool) throws -> CGImage {
        let width = 160
        let height = 90
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.4, green: 0.4, blue: 0.4, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if patterned {
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 20, y: 20, width: 60, height: 30))
        }
        return try #require(context.makeImage())
    }

    @Test("纯色图量出来是纯色，有图案的不是")
    func measuresFlatAndPatterned() throws {
        #expect(FrameMath.isFlat(ImageEncoding.measure(try image(patterned: false))))
        #expect(!FrameMath.isFlat(ImageEncoding.measure(try image(patterned: true))))
    }

    @Test("画质越低，同一张图编出来越小")
    func lowerQualityIsSmaller() throws {
        let picture = try image(patterned: true)

        let high = try ImageEncoding.jpeg(picture, quality: 0.92)
        let low = try ImageEncoding.jpeg(picture, quality: 0.1)

        #expect(low.count < high.count)
    }
}

struct VideoErrorTextTests {
    private func avError(_ code: AVError.Code) -> NSError {
        NSError(domain: AVFoundationErrorDomain, code: code.rawValue)
    }

    @Test("系统没给出原因时只有基础说明")
    func onlySaysUnreadableWithoutAReason() {
        #expect(VideoErrorText.describe(nil) == WeizhangMessages.videoUnreadable)
    }

    @Test("格式不支持与解码失败要说清原因：处理办法不一样")
    func explainsTheTwoCasesThatNeedDifferentAdvice() {
        let unsupported = AVError.Code.decoderNotFound.rawValue
        #expect(
            VideoErrorText.describe(avError(.decoderNotFound))
                == "\(WeizhangMessages.videoUnreadable)（系统错误码 \(unsupported)：不支持这个视频的格式或编码）")
        let damaged = AVError.Code.decodeFailed.rawValue
        #expect(
            VideoErrorText.describe(avError(.decodeFailed))
                == "\(WeizhangMessages.videoUnreadable)（系统错误码 \(damaged)：解码失败，文件可能不完整）")
    }

    @Test("受保护的视频也说清楚")
    func explainsProtectedVideos() {
        let code = AVError.Code.contentIsProtected.rawValue
        #expect(
            VideoErrorText.describe(avError(.contentIsProtected))
                == "\(WeizhangMessages.videoUnreadable)（系统错误码 \(code)：视频受保护，不能读取）")
    }

    @Test("不认识的错误码留着，不丢")
    func keepsACodeItDoesNotKnow() {
        let code = AVError.Code.unknown.rawValue
        #expect(
            VideoErrorText.describe(avError(.unknown)) == "\(WeizhangMessages.videoUnreadable)（系统错误码 \(code)）")
    }

    @Test("别的域的错误带上域名：错误码会与 AVFoundation 的重名")
    func keepsTheDomainOfOtherErrors() {
        let error = NSError(domain: NSCocoaErrorDomain, code: 260)

        #expect(
            VideoErrorText.describe(error)
                == "\(WeizhangMessages.videoUnreadable)（系统错误码 NSCocoaErrorDomain 260）")
    }
}
