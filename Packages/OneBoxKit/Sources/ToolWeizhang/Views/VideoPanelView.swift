import OneBoxCore
import OneBoxDesign
import SwiftUI

/// VideoPanelView 是视频卡片里分隔线下面的部分，对应 Web `VideoPanel.vue`：
/// 播放器、识别出的时间与位置、进度条与起止点、左右微调、截取当前画面、已截的几张。
/// 播放器按选中的那个视频建，换了视频就整个重来；它读到视频的长度之后，结束点默认放在视频末尾。
struct VideoPanelView: View {
    let editor: ReportEditorModel
    let video: PickedVideo
    let meta: WeizhangMeta
    let toasts: ToastCenter

    @State private var player: VideoPlayerModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let player {
                PanelContent(editor: editor, player: player, meta: meta, toasts: toasts)
            }
        }
        // 播放器会打开文件、挂上观察者，不能随父视图每次重画就造一个：按视频造一次，换了视频才换。
        // 任务挂在一块透明的底上：播放器造出来之前这里什么也没有，挂在空内容上的任务不会运行。
        .background {
            Color.clear.task(id: video) {
                let model = VideoPlayerModel(url: video.url)
                // 播放器归这个视图，编辑器归页面；前者只在后者眼皮底下活着，直接持有编辑器不会成环。
                model.onLength = { seconds in editor.setDuration(seconds) }
                player = model
            }
        }
    }
}

private struct PanelContent: View {
    @Bindable var editor: ReportEditorModel
    let player: VideoPlayerModel
    let meta: WeizhangMeta
    let toasts: ToastCenter

    @State private var viewing: ReportShot?
    @State private var recognizingCurrent = false

    private var recognizing: Bool {
        recognizingCurrent || editor.intake.recognition.phase == .working
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            screen
            if let result = editor.intake.frameResult { ReadoutsView(result: result) }
            HStack {
                Spacer(minLength: 0)
                OneBoxButton(
                    WeizhangMessages.recognizeCurrent, systemImage: "arrow.clockwise", variant: .secondary,
                    size: .small, isLoading: recognizing
                ) {
                    player.pause()
                    recognizingCurrent = true
                    Task {
                        await editor.recognizeCurrent(at: player.current)
                        recognizingCurrent = false
                    }
                }
                .disabled(!player.ready || recognizing)
                .accessibilityIdentifier("weizhang.new.recognizeCurrent")
            }
            if !player.failure.isEmpty { failure }
            scrubber
            controls
            clipSummary
            captureRow
            ShotGridView(
                shots: editor.shots, slotCount: editor.shotCount,
                onEnlarge: { viewing = $0 }, onDelete: { editor.removeShot(id: $0.id) })
        }
        .sheet(item: $viewing) { shot in
            let number = (editor.shots.firstIndex { $0.id == shot.id } ?? 0) + 1
            ShotViewerSheet(editor: editor, meta: meta, toasts: toasts, shot: shot, number: number)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.new.panel")
    }

    // MARK: 画面与读数

    /// screen 是播放器的画面：黑底，按视频的比例缩进 16:9 的框里。
    private var screen: some View {
        ZStack {
            Token.scrim
            PlayerLayerView(player: player.player)
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Radius.control))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WeizhangMessages.playerLabel)
        .accessibilityIdentifier("weizhang.new.player")
    }

    private var failure: some View {
        InlineAlert(message: player.failure)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("weizhang.new.player.failure")
    }

    // MARK: 进度条

    private var timeText: String {
        WeizhangPresentation.playbackTime(current: player.current, length: player.length)
    }

    private var scrubber: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Slider(
                value: Binding(get: { player.current }, set: { player.moveTo($0) }),
                in: 0...max(player.length, 0.01), step: 0.01
            )
            .tint(Token.accent)
            .disabled(!player.ready)
            .accessibilityLabel(WeizhangMessages.playbackPosition)
            .accessibilityValue(timeText)
            .accessibilityIdentifier("weizhang.new.scrubber")
            rangeBar
            Text(timeText)
                .font(Typography.rowDetail)
                .monospacedDigit()
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.new.time")
        }
    }

    /// rangeBar 在进度条下面用一条细线标出起止点之间的这一段。
    private var rangeBar: some View {
        let fractions = WeizhangPresentation.rangeFractions(
            start: editor.clip.start, end: editor.clip.end, length: player.length)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Token.shade.opacity(0.06))
                Capsule()
                    .fill(Token.accent)
                    .frame(width: proxy.size.width * (fractions.to - fractions.from))
                    .offset(x: proxy.size.width * fractions.from)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    // MARK: 控制

    private var controls: some View {
        VStack(spacing: Spacing.sm) {
            row {
                OneBoxButton(
                    WeizhangMessages.nudgeBack(Self.nudgeText), systemImage: "chevron.left", variant: .secondary,
                    size: .small, fullWidth: true
                ) { player.nudge(-VideoPlayerModel.nudgeSeconds) }
                .accessibilityIdentifier("weizhang.new.nudgeBack")
                OneBoxButton(
                    player.playing ? WeizhangMessages.pause : WeizhangMessages.play,
                    systemImage: player.playing ? "pause.fill" : "play.fill", variant: .secondary, size: .small,
                    fullWidth: true
                ) { player.toggle() }
                .accessibilityIdentifier("weizhang.new.play")
                OneBoxButton(
                    WeizhangMessages.nudgeForward(Self.nudgeText), systemImage: "chevron.right", variant: .secondary,
                    size: .small, fullWidth: true
                ) { player.nudge(VideoPlayerModel.nudgeSeconds) }
                .accessibilityIdentifier("weizhang.new.nudgeForward")
            }
            row {
                OneBoxButton(WeizhangMessages.markStart, variant: .secondary, size: .small, fullWidth: true) {
                    editor.clip.start = player.current
                }
                .accessibilityIdentifier("weizhang.new.markStart")
                OneBoxButton(WeizhangMessages.markEnd, variant: .secondary, size: .small, fullWidth: true) {
                    editor.clip.end = player.current
                }
                .accessibilityIdentifier("weizhang.new.markEnd")
            }
        }
        .disabled(!player.ready)
    }

    /// nudgeText 是微调的秒数怎么写（0.5）：与 `nudgeSeconds` 同源，改一处两边一致。
    private static var nudgeText: String { "\(VideoPlayerModel.nudgeSeconds)" }

    /// row 把几个等宽的按钮排成一行；字放大后一行排不下，就改成上下排。
    private func row<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm, content: content)
            VStack(spacing: Spacing.sm, content: content)
        }
    }

    // MARK: 起止点与截图

    @ViewBuilder private var clipSummary: some View {
        let valid = editor.clip.end > editor.clip.start
        Text(
            WeizhangPresentation.clipSummary(
                start: editor.clip.start, end: editor.clip.end, estimateBytes: editor.clipEstimateBytes)
        )
        .font(Typography.rowDetail)
        .monospacedDigit()
        .foregroundStyle(valid ? .inkSoft : .danger)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("weizhang.new.clipSummary")
        if let warning = WeizhangPresentation.clipTooLargeWarning(
            estimateBytes: editor.clipEstimateBytes, limitBytes: meta.maxClipBytes)
        {
            Text(warning)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.new.clipLarge")
        }
    }

    private var captureRow: some View {
        let full = editor.shots.count >= editor.shotCount
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) { captureControls(full: full) }
            VStack(alignment: .leading, spacing: Spacing.sm) { captureControls(full: full) }
        }
        .padding(.top, Spacing.sm)
    }

    @ViewBuilder
    private func captureControls(full: Bool) -> some View {
        OneBoxButton(
            WeizhangMessages.captureButton(count: editor.shots.count, total: editor.shotCount),
            systemImage: "camera", isLoading: editor.capturing
        ) {
            // 先停下，再取用户看到的那一帧：播放时点截取，截到的也该是停下的那一刻。
            player.pause()
            Task { await editor.capture(at: player.current) }
        }
        .disabled(!player.ready || full)
        .accessibilityIdentifier("weizhang.new.capture")
        if full {
            Text(WeizhangMessages.shotsFull)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.new.shotsFull")
        }
    }
}
