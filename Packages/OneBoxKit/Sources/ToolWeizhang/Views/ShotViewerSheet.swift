import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ShotViewerSheet 是放大看一张截图的弹层，对应 Web 里点开缩略图的那个对话框：
/// 大图下面写取自视频的哪一刻与原始分辨率，再下面是车牌识别的结果，好让用户对着画面里的车牌核对。
/// 表单被弹层遮住，所以粘贴车牌图的入口和识别的进展、失败原因也要放在这里。
struct ShotViewerSheet: View {
    let editor: ReportEditorModel
    let meta: WeizhangMeta
    let toasts: ToastCenter
    let shot: ReportShot
    let number: Int

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                // 框随截图的比例走（横拍的是 16:9、竖拍的是 9:16），不留黑边；放不下时按比例缩小。
                ShotImage(id: shot.id, jpeg: shot.jpeg, maxPixel: 2048, contentMode: .fit)
                    .aspectRatio(max(Double(shot.width), 1) / max(Double(shot.height), 1), contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(.rect(cornerRadius: Radius.control))
                    // 截图的黑边在深色背景上看不出边界：描一圈细线。
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(WeizhangMessages.shotTitle(number))
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("weizhang.new.shotLarge")
                plate
                PlateImageControls(editor: editor, toasts: toasts, idPrefix: "weizhang.new.shotLarge.plate")
                Spacer(minLength: 0)
            }
            .padding(Spacing.lg)
            .background(Token.canvas)
            .navigationTitle(WeizhangMessages.shotTitle(number))
            .navigationSubtitle(WeizhangPresentation.shotDetail(shot))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.new.shotLarge.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.new.shotViewer")
    }

    /// plate 是车牌识别的进展或结果：识别中、失败的原因、或读到的车牌（加车牌类型的名称）；没有识别过就什么也不写。
    @ViewBuilder private var plate: some View {
        switch editor.plateNote.phase {
        case .working:
            HStack(spacing: Spacing.sm) {
                ProgressView().controlSize(.small)
                Text(editor.plateNote.message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weizhang.new.plate.working")
        case .failed:
            Text(editor.plateNote.message)
                .font(Typography.rowDetail)
                .foregroundStyle(.danger)
                .accessibilityIdentifier("weizhang.new.plate.failed")
        case .idle, .done:
            if let result = editor.plateResult {
                let typeLabel = meta.carTypes.first { $0.code == result.carType }?.label ?? ""
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) { plateTexts(result, typeLabel) }
                    VStack(alignment: .leading, spacing: Spacing.xs) { plateTexts(result, typeLabel) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.new.plate.result")
            }
        }
    }

    @ViewBuilder
    private func plateTexts(_ result: WeizhangPlateResult, _ typeLabel: String) -> some View {
        Text(WeizhangMessages.plateReading)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
        Text(result.plate)
            .font(.title2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.ink)
        if !typeLabel.isEmpty {
            Text(typeLabel)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
    }
}
