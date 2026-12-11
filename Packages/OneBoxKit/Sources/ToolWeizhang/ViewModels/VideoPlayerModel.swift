// AVPlayer 与它的观察者系统还没标 Sendable；这里的一切都只在主线程上用。
@preconcurrency import AVFoundation
import Foundation
import Observation

/// VideoPlayerModel 是「新建举报」里那个静音的播放器，对应 Web `VideoPanel.vue` 的 `<video>` 那一半：
/// 读出视频的长度（读不出就保持不可用）、播放与暂停、拖到某一刻、左右微调。
/// 定位一律先暂停：一边播放一边定位时，画面和时间对不上，而截图要的就是「停在这一帧」。
@MainActor @Observable
public final class VideoPlayerModel {
    /// nudgeSeconds 是微调一次挪多少秒：行车记录仪的违法瞬间往往就在相邻的半秒里。
    public static let nudgeSeconds = 0.5
    /// endTolerance 是离结尾这么近就算播完了（秒）：播放器停在最后一帧时，时间可能差一点点才到长度。
    static let endTolerance = 0.05

    /// current 是播放到的秒数。
    public private(set) var current = 0.0
    /// length 是视频的长度（秒）；还没读到、或读不出确定的长度时是 0。
    public private(set) var length = 0.0
    public private(set) var playing = false
    /// failure 是视频打不开的原因，写给用户看；空串是没出错。
    public private(set) var failure = ""

    /// onLength 在读到视频长度时调用一次：表单据此把结束点默认放在视频的末尾。
    @ObservationIgnored public var onLength: (@MainActor (Double) -> Void)?
    /// player 交给画面层显示；别处不要直接操作它。
    @ObservationIgnored public let player: AVPlayer

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(url: URL) {
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        // 静音：行车记录仪的录音没有用，手机也不该突然出声。播到头就停在最后一帧。
        player.isMuted = true
        player.actionAtItemEnd = .pause

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finished() }
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let error = item.error
            Task { @MainActor [weak self] in self?.fail(error) }
        }
        let asset = item.asset
        loadTask = Task { [weak self] in
            do {
                let (playable, duration) = try await asset.load(.isPlayable, .duration)
                guard playable else { throw VideoOpenFailure() }
                self?.loaded(duration.seconds)
            } catch is CancellationError {
                return
            } catch {
                self?.fail(error is VideoOpenFailure ? nil : error)
            }
        }
    }

    isolated deinit {
        loadTask?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        player.pause()
    }

    /// ready 为真时才能播放、拖动和截取：要先知道视频有多长。
    public var ready: Bool { length > 0 && failure.isEmpty }

    // MARK: 操作

    /// toggle 播放或暂停；播完了再点就从头播。
    public func toggle() {
        guard ready else { return }
        if playing {
            pause()
            return
        }
        if current >= length - Self.endTolerance { moveTo(0) }
        player.play()
        playing = true
    }

    /// pause 暂停；正在播放时把停下的时刻记成「现在」：时间观察器每 0.1 秒才报一次，不对一下，截图与起止点会落在用户看到的那一帧之前。
    /// 本来就停着时不动 `current`：那是用户拖到或微调到的值，播放器报的时间会差出一点点（0.5 变成 0.4999）。
    public func pause() {
        let wasPlaying = playing
        player.pause()
        playing = false
        guard wasPlaying else { return }
        let stopped = player.currentTime().seconds
        if stopped.isFinite { current = min(length, max(0, stopped)) }
    }

    /// moveTo 挪到某个时刻（超出视频的收回到两头），先暂停，免得一边播放一边定位时画面和时间对不上。
    public func moveTo(_ time: Double) {
        guard length > 0 else { return }
        let target = min(length, max(0, time))
        pause()
        // 要的是那一刻的那一帧，不是附近最方便解的关键帧：违法瞬间往往就差半秒。
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        current = target
    }

    public func nudge(_ delta: Double) {
        moveTo(current + delta)
    }

    // MARK: 播放器的消息

    /// loaded 记下读到的长度；没有确定长度的视频（时长无穷或读不出来）没法拖动和截取，保持不可用。
    private func loaded(_ seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        length = seconds
        onLength?(seconds)
    }

    private func fail(_ error: (any Error)?) {
        guard failure.isEmpty else { return }
        failure = VideoErrorText.describe(error)
        pause()
    }

    /// tick 在播放时跟着播放器的时间走；暂停时由 `moveTo` 自己记，不去和用户拖动的滑块抢。
    private func tick(_ time: CMTime) {
        guard playing, time.seconds.isFinite else { return }
        current = min(length, max(0, time.seconds))
    }

    private func finished() {
        playing = false
        current = length
    }
}

/// VideoOpenFailure 是系统说这个视频不能播，却没有给出具体的错误。
private struct VideoOpenFailure: Error {}
