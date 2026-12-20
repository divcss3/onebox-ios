import OneBoxCore
import OneBoxDesign
import SwiftUI

/// PlacesVideoPlayer 是点视频封面上的播放键之后盖在详情页上的全屏播放器：先把整段视频下载到本机（`PlacesModel.videoFile`），
/// 再用系统播放器的引擎播；进度条上与搜索相符的片段涂成蓝色，一开始就从命中的第一段播。
///
/// 画面、缩放与往下拖的手势由 UIKit 舞台（`PlacesPlayerStageView`）画；这一层只管下载与阶段、画控件层
/// （关闭键、控制条、载入中与失败提示，经 `ChromeRegions` 只在自己登记的位置接收触摸）与读屏的「返回」。
/// 点 ✕ 回到详情页；往下拖过阈值连详情页一起收回网格。
struct PlacesVideoPlayer: View {
    let item: MediaItem
    let ranges: [MatchRange]
    /// insets 是屏幕真实的安全区：舞台铺满屏幕、忽略了安全区，关闭键与控制条要自己躲开刘海与主屏幕指示条。
    let insets: EdgeInsets
    /// sourceFrame 回答这一格在网格里的屏幕位置；往下拖关闭时视频往那里飞。
    let sourceFrame: (String) -> CGRect?
    /// onClose 是点 ✕ 或读屏「返回」：关掉播放器回到详情页。
    let onClose: () -> Void
    /// onDismissToGrid 是往下拖收起之后：连详情页一起关掉回到网格。
    let onDismissToGrid: () -> Void
    /// onUnderlayHidden 在往下拖时藏起或恢复下面的详情舞台，让网格从黑底后面透出来。
    let onUnderlayHidden: (Bool) -> Void

    @Environment(PlacesModel.self) private var model
    @State private var phase = Phase.loading
    /// attempt 每点一次「重试」加一：`.task(id:)` 据此重新下载。
    @State private var attempt = 0
    @State private var regions = ChromeRegions()

    private enum Phase {
        case loading
        case failed(String)
        case ready(PlacesPlayerModel)
    }

    private var readyModel: PlacesPlayerModel? {
        if case .ready(let player) = phase { return player }
        return nil
    }

    /// events 是舞台报来的事；阶段变了会随 `update` 一起送进舞台，所以点画面播放/暂停拿到的总是此刻的播放器。
    private var events: PlacesPlayerStageController.Events {
        PlacesPlayerStageController.Events(
            togglePlayback: { readyModel?.toggle() },
            close: onClose,
            dismissToGrid: onDismissToGrid,
            setUnderlayHidden: onUnderlayHidden)
    }

    var body: some View {
        PlacesPlayerStageView(
            item: item, player: readyModel?.player, sourceFrame: sourceFrame,
            events: events, regions: regions,
            chrome: AnyView(chrome(insets: insets).onPhoto().environment(\.chromeRegions, regions))
        )
        .ignoresSafeArea()
        .task(id: attempt) { await prepare() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
        .accessibilityIdentifier("places.player")
    }

    /// prepare 下载并建播放器；视图撤掉时任务被取消，下载随之停下（已下载完的文件留在缓存里，下次直接用）。
    private func prepare() async {
        phase = .loading
        do {
            let url = try await model.videoFile(for: item)
            guard !Task.isCancelled else { return }
            phase = .ready(
                PlacesPlayerModel(url: url, startAt: ranges.first?.start ?? 0, autoplay: model.autoplaysVideo))
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            phase = .failed(describeError(error))
        }
    }

    // MARK: 控件

    private func chrome(insets: EdgeInsets) -> some View {
        ZStack {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            if case .ready(let player) = phase {
                PlayerControls(player: player, ranges: ranges)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.bottom, insets.bottom + Spacing.lg)
                    .chromeRegion("player.controls")
            }
        }
        .overlay(alignment: .topLeading) {
            closeButton
                .padding(.horizontal, Spacing.lg)
                .padding(.top, insets.top + Spacing.xs)
                .chromeRegion("player.close")
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .loading:
            VStack(spacing: Spacing.md) {
                ProgressView().controlSize(.large)
                Text(PlacesCopy.videoLoading)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("places.player.loading")
        case .failed(let message):
            InlineAlert(title: PlacesCopy.videoFailureTitle, message: message) { attempt += 1 }
                .padding(Spacing.lg)
                .chromeRegion("player.alert")
                .accessibilityIdentifier("places.player.failure")
        case .ready(let player):
            if !player.failure.isEmpty {
                InlineAlert(title: PlacesCopy.videoFailureTitle, message: player.failure)
                    .padding(Spacing.lg)
                    .chromeRegion("player.alert")
                    .accessibilityIdentifier("places.player.failure")
            }
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark").font(.title3.weight(.semibold))
        }
        .buttonStyle(.floating)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(PlacesCopy.closePlayer)
        .accessibilityIdentifier("places.player.close")
    }
}

/// PlayerControls 是播放器底部的玻璃条：播放与暂停，加一根可拖动的进度条（命中的片段是蓝色）和两端的时间。
private struct PlayerControls: View {
    let player: PlacesPlayerModel
    let ranges: [MatchRange]

    var body: some View {
        HStack(spacing: Spacing.md) {
            Button {
                player.toggle()
            } label: {
                Image(systemName: player.playing ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
            .accessibilityLabel(player.playing ? PlacesCopy.pause : PlacesCopy.play)
            .accessibilityIdentifier("places.player.toggle")
            PlayerScrubber(player: player, ranges: ranges)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        .foregroundStyle(.ink)
        .disabled(!player.ready)
        .opacity(player.ready ? 1 : 0.5)
    }
}

/// PlayerScrubber 是进度条本体：按在哪里、拖到哪里，视频就跟到哪里；底下一行是已播放与总长度。
/// 读屏用「调高、调低」前进后退 5 秒。
private struct PlayerScrubber: View {
    let player: PlacesPlayerModel
    let ranges: [MatchRange]

    /// step 是读屏每调一下挪的秒数。
    private static let step = 5.0

    var body: some View {
        VStack(spacing: Spacing.xs) {
            GeometryReader { proxy in
                VideoRangeBar(duration: player.length, ranges: ranges, position: player.current)
                    .frame(height: 8)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                player.scrub(
                                    to: VideoRangeLayout.seconds(
                                        atX: value.location.x, width: proxy.size.width, duration: player.length))
                            }
                            .onEnded { _ in player.endScrub() })
            }
            .frame(height: Metrics.minTapTarget)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(PlacesCopy.playbackPosition)
            .accessibilityValue(PlacesFormat.playbackTime(player.current))
            .accessibilityHint(ranges.isEmpty ? "" : PlacesCopy.rangesLabel(ranges))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: player.move(by: Self.step)
                case .decrement: player.move(by: -Self.step)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("places.player.scrubber")
            HStack {
                Text(PlacesFormat.playbackTime(player.current))
                    .accessibilityIdentifier("places.player.time")
                Spacer(minLength: Spacing.sm)
                Text(PlacesFormat.playbackTime(player.length))
                    .accessibilityIdentifier("places.player.length")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.inkSoft)
            .padding(.bottom, Spacing.xs)
        }
    }
}
