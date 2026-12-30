// AVPlayer 与它的观察者系统还没标 Sendable；这里的一切都只在主线程上用。
@preconcurrency import AVFoundation
import Foundation
import Observation
import OneBoxCore

/// PlacesPlayerModel 是「地点」里播视频的播放器：读出长度、播放与暂停、拖到某一刻。
/// 视频由 `PlacesVideoStream` 边下边播（播放器要哪一段就带着凭据取哪一段），读到长度之后先挪到搜索命中的第一段再开始播。
@MainActor @Observable
final class PlacesPlayerModel {
    /// endTolerance 是离结尾这么近就算播完了（秒）：播放器停在最后一帧时，时间可能差一点点才到长度。
    static let endTolerance = 0.05
    /// scrubTolerance 是手指拖着进度条时 seek 容许的误差（秒）：落在附近的关键帧上，拖起来才跟手；松手时再按准确的位置定。
    static let scrubTolerance = 0.5

    /// current 是播放到的秒数。
    private(set) var current = 0.0
    /// length 是视频的长度（秒）；还没读到、或读不出确定的长度时是 0。
    private(set) var length = 0.0
    private(set) var playing = false
    /// failure 是视频打不开的原因，写给用户看；空串是没出错。
    private(set) var failure = ""
    /// buffered 是系统播放器已缓冲到的时间段（秒），进度条据此画出稍亮的底色。
    private(set) var buffered: [ClosedRange<Double>] = []

    /// player 交给画面层显示；别处不要直接操作它。
    @ObservationIgnored let player: AVPlayer
    /// stream 要跟着播放器一直活着：`AVAssetResourceLoader` 只弱引用 delegate，它也是放掉播放器时断掉分段请求的把手。
    @ObservationIgnored private let stream: PlacesVideoStream?

    @ObservationIgnored private let startAt: Double
    @ObservationIgnored private let autoplay: Bool
    @ObservationIgnored private var scrubbing = false
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var bufferedObservation: NSKeyValueObservation?
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    /// startAt 是读到长度之后先挪到的那一秒（搜索命中的第一段的起点）；`autoplay` 为假时停在那里等用户点播放。
    /// `stream` 是边下边播的来源（本地文件为 nil），要由播放器一直拿着。
    init(asset: AVURLAsset, stream: PlacesVideoStream? = nil, startAt: Double = 0, autoplay: Bool = true) {
        let item = AVPlayerItem(asset: asset)
        player = AVPlayer(playerItem: item)
        self.stream = stream
        // 播到头就停在最后一帧。
        player.actionAtItemEnd = .pause
        self.startAt = startAt
        self.autoplay = autoplay
        // 视频带声音：静音键拨到静音时也要放出来，与系统的「照片」一致。
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)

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
        bufferedObservation = item.observe(\.loadedTimeRanges, options: [.new]) { item, _ in
            let ranges = Self.bufferedSeconds(from: item.loadedTimeRanges)
            Task { @MainActor [weak self] in self?.buffered = ranges }
        }
        let asset = item.asset
        loadTask = Task { [weak self] in
            do {
                let (playable, duration) = try await asset.load(.isPlayable, .duration)
                guard playable else { throw PlayerOpenFailure() }
                self?.loaded(duration.seconds)
            } catch is CancellationError {
                return
            } catch {
                self?.fail(error is PlayerOpenFailure ? nil : error)
            }
        }
    }

    /// init(url:) 直接用本机的视频文件建播放器（单元测试与不经过服务器的视频用）；真播放走带 `PlacesVideoStream` 的 init。
    convenience init(url: URL, startAt: Double = 0, autoplay: Bool = true) {
        self.init(asset: AVURLAsset(url: url), startAt: startAt, autoplay: autoplay)
    }

    isolated deinit {
        loadTask?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        player.pause()
    }

    /// ready 为真时才能播放与拖动：要先知道视频有多长。
    var ready: Bool { length > 0 && failure.isEmpty }

    // MARK: 操作

    /// toggle 播放或暂停；播完了再点就从头播。
    func toggle() {
        if playing { pause() } else { play() }
    }

    func play() {
        guard ready else { return }
        if current >= length - Self.endTolerance { seek(to: 0, tolerance: 0) }
        player.play()
        playing = true
    }

    func pause() {
        let wasPlaying = playing
        player.pause()
        playing = false
        // 时间观察器每 0.1 秒才报一次，停下的这一刻要自己记，进度条才不会比画面慢半拍。
        guard wasPlaying else { return }
        let stopped = player.currentTime().seconds
        if stopped.isFinite { current = min(length, max(0, stopped)) }
    }

    /// scrub 是手指拖着进度条挪到某一刻（超出视频的收回到两头）：播放还是暂停保持不变，拖着的时候用宽松的 seek；
    /// 松手时 `endScrub` 再按准确的位置定一次。
    func scrub(to time: Double) {
        guard length > 0 else { return }
        scrubbing = true
        seek(to: min(length, max(0, time)), tolerance: Self.scrubTolerance)
    }

    func endScrub() {
        guard scrubbing else { return }
        scrubbing = false
        seek(to: current, tolerance: 0)
    }

    /// move 挪到某一刻并保持播放状态（读屏用「调高、调低」调进度，一次几秒）。
    func move(by delta: Double) {
        guard length > 0 else { return }
        seek(to: min(length, max(0, current + delta)), tolerance: 0)
    }

    private func seek(to target: Double, tolerance: Double) {
        let slack = CMTime(seconds: tolerance, preferredTimescale: 600)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: slack, toleranceAfter: slack)
        current = target
    }

    // MARK: 播放器的消息

    /// bufferedSeconds 把 `AVPlayerItem.loadedTimeRanges` 里的时间段换成秒；零长的或算不出有限秒数的略过。
    nonisolated static func bufferedSeconds(from values: [NSValue]) -> [ClosedRange<Double>] {
        values.compactMap { value in
            let range = value.timeRangeValue
            let start = CMTimeGetSeconds(range.start)
            let end = CMTimeGetSeconds(CMTimeRangeGetEnd(range))
            guard start.isFinite, end.isFinite, end > start else { return nil }
            return start...end
        }
    }

    /// loaded 记下读到的长度；没有确定长度的视频（时长无穷或读不出来）没法拖动，保持不可用。
    private func loaded(_ seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        length = seconds
        if let current = player.currentItem?.loadedTimeRanges {
            buffered = Self.bufferedSeconds(from: current)
        }
        // 命中的第一段在最后半秒之内时从头看：停在结尾什么也看不到。
        let start = startAt < seconds - 0.5 ? max(startAt, 0) : 0
        if start > 0 { seek(to: start, tolerance: 0) }
        if autoplay { play() }
    }

    private func fail(_ error: (any Error)?) {
        guard failure.isEmpty else { return }
        // 边下边播时加载器记着服务器的话（或网络失败的话），优先说那一句；本地文件打不开才说兜底的话。
        let reported = stream?.failureMessage ?? ""
        if !reported.isEmpty {
            failure = reported
        } else if let api = error as? ApiError {
            failure = api.message
        } else {
            failure = PlacesCopy.videoUnplayable
        }
        pause()
    }

    /// tick 在播放时跟着播放器的时间走；暂停与手指拖动时进度由 `seek` 自己记，不去和用户的手抢。
    private func tick(_ time: CMTime) {
        guard playing, !scrubbing, time.seconds.isFinite else { return }
        current = min(length, max(0, time.seconds))
    }

    private func finished() {
        playing = false
        current = length
    }
}

/// PlayerOpenFailure 是系统说这个视频不能播，却没有给出具体的错误。
private struct PlayerOpenFailure: Error {}
