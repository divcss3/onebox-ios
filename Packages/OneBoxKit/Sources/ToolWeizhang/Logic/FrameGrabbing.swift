import Foundation

// 识别只要一张图：从视频里取首帧交给服务器的 OCR，整段视频的上传是另一件事（见 docs/violation-report.md「识别是怎么做的」）。
// 这个文件是取帧的规则，不碰 AVFoundation：取哪一帧、什么算「没有内容」、JPEG 压到多大，都能用假的画面来测。

/// CapturedFrame 是从视频里取出的一帧：JPEG、它在视频里的时刻（秒）与原始分辨率。
public struct CapturedFrame: Sendable, Equatable {
    public let jpeg: Data
    public let time: Double
    public let width: Int
    public let height: Int

    public init(jpeg: Data, time: Double, width: Int, height: Int) {
        self.jpeg = jpeg
        self.time = time
        self.width = width
        self.height = height
    }
}

/// FrameError 是取画面时的失败：话是写给用户看的，可以原样显示。
public struct FrameError: UserFacingError, Equatable {
    public let userMessage: String

    public init(_ message: String) { userMessage = message }

    /// seekFailed 是定位到某个时刻等太久、或解不出那一帧。
    public static let seekFailed = FrameError(WeizhangMessages.videoSeekFailed)
    /// encodeFailed 是拿到了画面却编不成图。
    public static let encodeFailed = FrameError(WeizhangMessages.frameEncodeFailed)
}

/// FrameStats 是一帧的亮度统计。
public struct FrameStats: Sendable, Equatable {
    /// mean 是亮度（0 到 255）的平均值。
    public let mean: Double
    /// deviation 是亮度的标准差：越大反差越大，纯色画面接近 0。
    public let deviation: Double

    public init(mean: Double, deviation: Double) {
        self.mean = mean
        self.deviation = deviation
    }
}

/// FrameMath 是判断一帧有没有内容的算法，口径与 Web `frame.ts` 的 `measureFrame`、`isFlat` 一致。
public enum FrameMath {
    /// flatDeviation 以下的画面算纯色：判断依据是「平不平」而不是「亮不亮」，
    /// 夜里的画面很暗，但行车记录仪叠加的白色时间文字让它有足够的反差，照样能识别。
    static let flatDeviation = 3.0
    /// sampleWidth 与 sampleHeight 是量亮度时缩成的小图：几千个像素足够看出平不平，4K 的整帧逐点算是浪费。
    static let sampleWidth = 64
    static let sampleHeight = 36

    /// measure 统计一块 RGBA 像素（每像素四个字节）的亮度。
    public static func measure(rgba: [UInt8]) -> FrameStats {
        let count = rgba.count / 4
        guard count > 0 else { return FrameStats(mean: 0, deviation: 0) }
        var lumas = [Double](repeating: 0, count: count)
        var sum = 0.0
        for index in 0..<count {
            let luma =
                0.299 * Double(rgba[index * 4]) + 0.587 * Double(rgba[index * 4 + 1])
                + 0.114 * Double(rgba[index * 4 + 2])
            lumas[index] = luma
            sum += luma
        }
        let mean = sum / Double(count)
        // 两遍算：用「平方的平均减平均的平方」在纯色画面上会因浮点误差得到一个不为零的值。
        var squares = 0.0
        for luma in lumas { squares += (luma - mean) * (luma - mean) }
        return FrameStats(mean: mean, deviation: (squares / Double(count)).squareRoot())
    }

    /// isFlat 判断是不是纯色的、没有内容的画面：纯色画面上识别不出任何东西。
    public static func isFlat(_ stats: FrameStats) -> Bool { stats.deviation < flatDeviation }
}

/// JPEGLadder 是把画面编成不超过上限的 JPEG：先用高画质，超过就降一档再试，直到不超过或没有更低的档位。
public enum JPEGLadder {
    /// maxBytes 比服务器收单张图的上限（12 MiB，见后端 `maxFrameBytes`）低得多：
    /// 4K 的 JPEG 通常 1 到 3 MB，只有极少数画面会逼近它，那时宁可糊一点也不要被拒。与 Web 一致。
    static let maxBytes = 7.5 * 1024 * 1024
    static let qualities: [Double] = [0.92, 0.85, 0.75, 0.6]

    /// encode 用 `produce` 按画质从高到低编码；最低一档仍超过上限就用它，不再往下。
    static func encode(_ produce: (Double) throws -> Data) throws -> Data {
        var data = try produce(qualities[0])
        for quality in qualities.dropFirst() {
            if Double(data.count) <= maxBytes { break }
            data = try produce(quality)
        }
        return data
    }
}

/// SampledFrame 是视频某一时刻的画面：它的亮度统计，和「就取这一帧」时要做的编码。
/// 编码推迟到决定要这一帧之后才做：每个候选都编一遍 JPEG 是浪费。
struct SampledFrame {
    let stats: FrameStats
    let capture: () throws -> CapturedFrame
}

/// FrameSource 是取帧的规则面对的视频：它有多长，以及某一时刻的画面。
protocol FrameSource {
    var duration: Double { get }
    func sample(at time: Double) async throws -> SampledFrame
}

/// FirstFrame 决定取视频的哪一帧交给 OCR。
enum FirstFrame {
    /// times 是试着取首帧的时刻（秒）：有的视频第 0 帧是黑的或纯色的（解码器还没吐出画面），往后挪几百毫秒就好了。
    static let times: [Double] = [0, 0.25, 0.5, 1]

    /// grab 依次试几个很靠前的时刻，取第一个有内容的画面；每个时刻都是纯色就取反差最大的那个。
    static func grab(from source: some FrameSource) async throws -> CapturedFrame {
        var best: SampledFrame?
        for time in times {
            // 比视频还长的时刻没有意义（极短的视频）。
            if time > 0, time >= source.duration { break }
            let sampled = try await source.sample(at: time)
            if !FrameMath.isFlat(sampled.stats) { return try sampled.capture() }
            if sampled.stats.deviation > (best?.stats.deviation ?? -1) { best = sampled }
        }
        guard let best else { throw FrameError.encodeFailed }
        return try best.capture()
    }
}

/// FrameGrabbing 从一段视频文件里取画面：识别用的首帧，和用户截取的违章画面。真实的实现用 AVFoundation，测试里换成假的。
public protocol FrameGrabbing: Sendable {
    func firstFrame(of url: URL) async throws -> CapturedFrame
    /// frame 取视频在 `time` 秒的那一帧：用户在播放器里停在哪一刻，截下来的就是哪一帧，不去挑「有内容」的。
    func frame(of url: URL, at time: Double) async throws -> CapturedFrame
}
