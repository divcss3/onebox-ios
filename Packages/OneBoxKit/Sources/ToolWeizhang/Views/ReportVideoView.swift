import AVKit
import OneBoxDesign
import SwiftUI

/// ReportVideoView 是举报详情里那段已截取的视频，对应 Web 的 `<video controls>`：16:9 的框，
/// 没点播放时只摆一个播放按钮；点了才下载，下载时写「正在下载视频…」，下载失败写原因并给「重试」，
/// 下好了用系统的播放器播（自带播放、拖动进度、全屏），并接着开始播放。
struct ReportVideoView: View {
    let model: ReportVideoModel
    /// onLoad 在点播放或重试时调用：由详情递增任务编号触发下载，详情关掉时任务随视图取消。
    let onLoad: () -> Void

    var body: some View {
        // 框的大小由 16:9 定死，里面的内容只管填；播放器与提示都不能反过来撑它。
        // 播放时是黑底（视频的上下黑边）；未播放、下载中与失败时的字是跟随明暗的，放在黑底上浅色模式下就看不清，换成淡底。
        Color.clear
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay { content }
            .background(isReady ? Token.scrim : Token.shade.opacity(0.04))
            .clipShape(.rect(cornerRadius: Radius.control))
            // 深色下画布与黑底的视频框几乎同色，描一圈细边，才看得出这里有个视频。
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(WeizhangMessages.videoLabel)
            .accessibilityIdentifier("weizhang.detail.video")
    }

    private var isReady: Bool {
        if case .ready = model.phase { return true }
        return false
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle:
            Button(action: onLoad) {
                Image(systemName: "play.fill")
                    .font(Typography.largeIcon)
                    .foregroundStyle(Token.onSolid)
                    .frame(width: 64, height: 64)
                    .background(Token.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(WeizhangMessages.play)
            .accessibilityIdentifier("weizhang.detail.video.play")
        case .loading:
            VStack(spacing: Spacing.sm) {
                ProgressView()
                    .tint(Token.accent)
                Text(WeizhangMessages.videoLoading)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weizhang.detail.video.loading")
        case .failed(let message):
            VStack(spacing: Spacing.sm) {
                Text(WeizhangMessages.videoFailedTitle)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.danger)
                Text(message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(.center)
                OneBoxButton(WeizhangMessages.retry, variant: .secondary, size: .small) {
                    onLoad()
                }
                .accessibilityIdentifier("weizhang.detail.video.retry")
            }
            .padding(Spacing.md)
        case .ready(let url):
            ReportPlayerView(url: url)
        }
    }
}

/// ReportPlayerView 播放一个本地的视频文件：用 AVKit 自带的播放器，控件、全屏、画中画都是系统的。
/// 用户刚点了播放才会走到这里，所以一出现就开始播放。
private struct ReportPlayerView: View {
    @State private var player: AVPlayer

    init(url: URL) {
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .onAppear { player.play() }
            .onDisappear { player.pause() }
            .accessibilityIdentifier("weizhang.detail.video.player")
    }
}
