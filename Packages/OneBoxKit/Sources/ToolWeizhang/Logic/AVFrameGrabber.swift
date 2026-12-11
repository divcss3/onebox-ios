// AVAssetImageGenerator 系统还没标 Sendable；这里每次取帧新建一个、只在这一次取帧里用，不会被并发访问。
@preconcurrency import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// AVFrameGrabber 用 AVFoundation 从视频文件里取首帧：不播放、不显示，只按时刻解出画面，
/// 原始分辨率（4K 的画面通常编成 1 到 3 MB 的 JPEG）、方向按视频自带的旋转摆正。取哪一帧由 `FirstFrame` 决定。
public struct AVFrameGrabber: FrameGrabbing {
    /// loadTimeout 与 seekTimeout 对应 Web 的 `LOAD_TIMEOUT_MS`（30 秒）与 `SEEK_TIMEOUT_MS`（15 秒）：
    /// 文件坏了或系统卡住时不能让「正在识别」一直转下去。
    let loadTimeout: Duration
    let seekTimeout: Duration

    public init(loadTimeout: Duration = .seconds(30), seekTimeout: Duration = .seconds(15)) {
        self.loadTimeout = loadTimeout
        self.seekTimeout = seekTimeout
    }

    /// firstFrame 取视频的首帧。解码与编码都很重，必须离开主线程。
    @concurrent
    public func firstFrame(of url: URL) async throws -> CapturedFrame {
        let source = try await open(url)
        do {
            return try await FirstFrame.grab(from: source)
        } catch {
            throw Self.translate(error)
        }
    }

    /// frame 取视频在 `time` 秒的那一帧。视频最末尾那一刻没有帧可取，比结尾早一点点的那一帧就是用户看到的最后一帧。
    @concurrent
    public func frame(of url: URL, at time: Double) async throws -> CapturedFrame {
        let source = try await open(url)
        let target = min(max(0, time), max(0, source.duration - Self.endMargin))
        do {
            return try await source.sample(at: target).capture()
        } catch {
            throw Self.translate(error)
        }
    }

    /// endMargin 是取最后一帧时离结尾留的余量（秒）：比一帧的时长（1/240 秒以上）短，又够让解码器找到最后一帧。
    static let endMargin = 0.001

    /// open 读出视频的长度并备好取帧的工具。
    private func open(_ url: URL) async throws -> AVFrameSource {
        let asset = AVURLAsset(url: url)
        let duration: Double
        do {
            let (readable, length) = try await withDeadline(
                loadTimeout, failure: FrameError(WeizhangMessages.videoUnreadable)
            ) {
                try await asset.load(.isReadable, .duration)
            }
            guard readable else { throw FrameError(VideoErrorText.describe(nil)) }
            duration = length.seconds
        } catch {
            throw Self.translate(error)
        }

        let generator = AVAssetImageGenerator(asset: asset)
        // 竖着拍的视频要按它自带的旋转摆正，识别用的画面和用户看到的得是同一个方向。
        generator.appliesPreferredTrackTransform = true
        // 要的是那一刻的那一帧，不是附近最方便解的关键帧：不收紧的话，0.25 秒与 0 秒常常取到同一帧。
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return AVFrameSource(generator: generator, duration: duration, seekTimeout: seekTimeout)
    }

    /// translate 把系统的错误换成写给用户看的话；取消、已经是用户话的原样放过。
    static func translate(_ error: any Error) -> any Error {
        if error is CancellationError || error is FrameError { return error }
        return FrameError(VideoErrorText.describe(error))
    }
}

/// AVFrameSource 是 `FrameSource` 的 AVFoundation 实现。
private struct AVFrameSource: FrameSource {
    let generator: AVAssetImageGenerator
    let duration: Double
    let seekTimeout: Duration

    func sample(at time: Double) async throws -> SampledFrame {
        let target = CMTime(seconds: time, preferredTimescale: 600)
        let generator = generator
        let (image, actual) = try await withDeadline(seekTimeout, failure: FrameError.seekFailed) {
            try await generator.image(at: target)
        }
        return SampledFrame(
            stats: ImageEncoding.measure(image),
            capture: {
                CapturedFrame(
                    jpeg: try ImageEncoding.jpegWithinLimit(image), time: actual.seconds, width: image.width,
                    height: image.height)
            })
    }
}

/// withDeadline 让一件事最多做 `limit` 这么久：到点还没做完就取消它、抛 `error`。
/// 被取消的那件事不响应取消的话，要等它自己结束才能返回，所以只用在会响应取消的系统调用上。
func withDeadline<Value: Sendable>(
    _ limit: Duration, failure error: any Error, operation: @escaping @Sendable () async throws -> Value
) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: limit)
            throw error
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { throw error }
        return first
    }
}

/// ImageEncoding 是画面的量与编码：亮度统计、编成 JPEG。
enum ImageEncoding {
    /// measure 把画面缩成一张很小的图再统计亮度：整帧逐点算是浪费，几千个像素足够看出平不平。
    static func measure(_ image: CGImage) -> FrameStats {
        let width = FrameMath.sampleWidth
        let height = FrameMath.sampleHeight
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return FrameMath.measure(rgba: pixels)
    }

    /// jpeg 按给定画质（0 到 1）把画面编成 JPEG。
    static func jpeg(_ image: CGImage, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw FrameError.encodeFailed }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw FrameError.encodeFailed }
        return data as Data
    }

    /// jpegWithinLimit 编成服务器肯收的大小：画质从高往低试，见 `JPEGLadder`。
    static func jpegWithinLimit(_ image: CGImage) throws -> Data {
        try JPEGLadder.encode { try jpeg(image, quality: $0) }
    }
}
