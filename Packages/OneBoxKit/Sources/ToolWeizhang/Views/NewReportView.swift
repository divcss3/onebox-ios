import OneBoxCore
import OneBoxDesign
import SwiftUI

/// NewReportView 是页面上的「新建举报」，对应 Web `NewReport.vue`：没选视频时是一句提示；选了视频就是三张卡片
/// （视频、违法位置、举报信息）加底部的「还有几项没有完成」与保存按钮。
struct NewReportView: View {
    let editor: ReportEditorModel
    let map: MapPickerModel
    let meta: WeizhangMeta
    let toasts: ToastCenter
    let onManageAddresses: () -> Void
    let onPickRemark: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(WeizhangMessages.newReportTitle)
            if let video = editor.intake.video {
                videoCard(video)
                locationCard
                infoCard
                footer
            } else {
                hintCard
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.new")
    }

    // MARK: 没有视频

    private var hintCard: some View {
        OneBoxCard {
            if editor.intake.isImporting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(WeizhangMessages.importing)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.new.importing")
            } else {
                Text(WeizhangMessages.pickHint)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.new.hint")
            }
        }
    }

    // MARK: 三张卡片

    private func videoCard(_ video: PickedVideo) -> some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 20) {
                VideoIntakeView(model: editor.intake)
                Divider()
                VideoPanelView(editor: editor, video: video, meta: meta, toasts: toasts)
            }
        }
    }

    private var locationCard: some View {
        titledCard(WeizhangMessages.locationTitle, id: "weizhang.location") {
            LocationPickerView(editor: editor, map: map, ready: meta.mapReady)
        }
    }

    private var infoCard: some View {
        titledCard(WeizhangMessages.reportInfoTitle, id: "weizhang.info") {
            ReportFormView(
                editor: editor, meta: meta, toasts: toasts, onManageAddresses: onManageAddresses,
                onPickRemark: onPickRemark)
        }
    }

    private func titledCard<Content: View>(
        _ title: String, id: String, @ViewBuilder content: () -> Content
    ) -> some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }

    // MARK: 保存

    /// footer 在左边列出保存不了的原因（只有点过一次「保存」之后才有），没有原因时说视频的上传进度；右边是保存按钮，
    /// 视频传完之前它是灰的。字放大后左右放不下，就上下排。
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                notes.frame(maxWidth: .infinity, alignment: .leading)
                saveButton
            }
            VStack(alignment: .leading, spacing: 12) {
                notes
                saveButton
            }
        }
    }

    /// notes 总是一个真实的容器：没有话说时它仍然占着左边，保存按钮才会留在右边，而不是顶到最左。
    private var notes: some View {
        let problems = editor.problems
        return VStack(alignment: .leading, spacing: 2) {
            if !problems.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(WeizhangMessages.problemsTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.danger)
                    ForEach(problems, id: \.self) { problem in
                        Text(problem)
                            .font(.subheadline)
                            .foregroundStyle(.danger)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("weizhang.new.problems")
            } else if !editor.saveHint.isEmpty {
                Text(editor.saveHint)
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.new.saveHint")
            }
        }
    }

    private var saveButton: some View {
        OneBoxButton(WeizhangMessages.save, isLoading: editor.saving) {
            Task { await editor.save() }
        }
        .disabled(!editor.uploadReady)
        .accessibilityIdentifier("weizhang.new.save")
    }
}
