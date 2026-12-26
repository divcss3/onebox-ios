import OneBoxCore
import OneBoxDesign
import SwiftUI

/// VideoIntakeView 是选好视频之后「新建举报」卡片里的内容，对应 Web `NewReport.vue` 里文件那一块：
/// 视频的名字与大小、放弃按钮（点两次）、上传与识别各自的进展。
struct VideoIntakeView: View {
    let model: VideoIntakeModel

    /// confirmingGiveUp 是「放弃」按下了第一次、等着确认。换了视频（或放弃了）要作废：上次问过的「确认放弃」不能留着。
    @State private var confirmingGiveUp = false

    var body: some View {
        if let video = model.video {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                header(video)
                VStack(alignment: .leading, spacing: Spacing.md) {
                    uploadRow
                    recognitionRow
                }
            }
            .onChange(of: video) { confirmingGiveUp = false }
        }
    }

    // MARK: 文件

    private func header(_ video: PickedVideo) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.md) {
                fileInfo(video)
                Spacer(minLength: 8)
                // 按钮按自己的宽度排：不然「确认放弃」会被文件名挤成两行的圆球。
                giveUpButtons(stacked: false).fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                fileInfo(video)
                giveUpButtons(stacked: false)
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                fileInfo(video)
                giveUpButtons(stacked: true)
            }
        }
    }

    private func fileInfo(_ video: PickedVideo) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(video.name)
                .font(Typography.rowDetail.monospaced())
                .foregroundStyle(.ink)
                .accessibilityIdentifier("weizhang.new.fileName")
            Text(Format.bytes(Double(video.size)))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.new.fileSize")
        }
    }

    /// giveUpButtons 两步共用同一个位置：「放弃」变成「确认放弃」，旁边多出一个「取消」。字放得很大时两个按钮上下排。
    private func giveUpButtons(stacked: Bool) -> some View {
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            if confirmingGiveUp {
                OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) {
                    confirmingGiveUp = false
                }
                .accessibilityLabel(WeizhangMessages.cancelGiveUpLabel)
                .accessibilityIdentifier("weizhang.new.giveUp.cancel")
            }
            OneBoxButton(
                confirmingGiveUp ? WeizhangMessages.confirmGiveUp : WeizhangMessages.giveUp,
                variant: confirmingGiveUp ? .dangerSolid : .plain, size: .small
            ) {
                if confirmingGiveUp {
                    confirmingGiveUp = false
                    model.giveUp()
                } else {
                    confirmingGiveUp = true
                }
            }
            .accessibilityLabel(confirmingGiveUp ? WeizhangMessages.confirmGiveUp : WeizhangMessages.giveUpLabel)
            .accessibilityIdentifier("weizhang.new.giveUp")
        }
    }

    // MARK: 上传与识别

    private var uploadRow: some View {
        IntakeStatusRow(label: WeizhangMessages.uploadLabel) {
            switch model.upload.phase {
            case .working:
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ProgressView(value: Double(model.upload.percent), total: 100)
                        .accessibilityLabel(WeizhangMessages.uploadProgressLabel)
                        .accessibilityValue("\(model.upload.percent)%")
                        .accessibilityIdentifier("weizhang.new.upload.progress")
                    Text(
                        WeizhangMessages.uploadProgress(
                            percent: model.upload.percent, sent: Format.bytes(Double(model.upload.sent)),
                            total: Format.bytes(Double(model.upload.total)))
                    )
                    .font(Typography.rowDetail)
                    .monospacedDigit()
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.new.upload.text")
                }
            case .done:
                Label(WeizhangMessages.uploaded, systemImage: "checkmark.circle")
                    .font(Typography.rowDetail)
                    .foregroundStyle(.success)
                    .accessibilityIdentifier("weizhang.new.upload.done")
            case .failed:
                failure(model.upload.error, id: "weizhang.new.upload", retry: model.retryUpload)
            case .idle:
                EmptyView()
            }
        }
    }

    private var recognitionRow: some View {
        IntakeStatusRow(label: WeizhangMessages.recognitionLabel) {
            switch model.recognition.phase {
            case .working:
                HStack(spacing: Spacing.sm) {
                    ProgressView().controlSize(.small)
                    Text(WeizhangMessages.recognizing)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.new.recognition.working")
            case .done:
                Text(model.recognition.message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.new.recognition.message")
            case .failed:
                failure(model.recognition.message, id: "weizhang.new.recognition", retry: model.retryRecognition)
            case .idle:
                EmptyView()
            }
        }
    }

    /// failure 是失败的原因加一个「重试」。
    private func failure(_ message: String, id: String, retry: @escaping @MainActor @Sendable () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(message)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .accessibilityIdentifier("\(id).error")
            OneBoxButton(WeizhangMessages.retry, variant: .secondary, size: .small, action: retry)
                .accessibilityIdentifier("\(id).retry")
        }
    }
}

/// IntakeStatusRow 是「上传」「识别」这样一行：标签在左、内容在右；字放得很大、一行放不下时标签放到内容上面。
private struct IntakeStatusRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                labelText.frame(minWidth: 44, alignment: .leading)
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                labelText
                content
            }
        }
    }

    private var labelText: some View {
        Text(label)
            .font(Typography.rowDetail.weight(.medium))
            .foregroundStyle(.ink)
    }
}
