import OneBoxCore
import OneBoxDesign
import SwiftUI

/// NewReportView 对应 Web `NewReport.vue`：没选视频时页面不占位（选视频在导航栏）；选了视频就是三组
/// （视频、违法位置、举报信息）加底部的「还有几项没有完成」与保存按钮。每一组的小标题在卡片外面，和系统的分组列表一样。
struct NewReportView: View {
    let editor: ReportEditorModel
    let map: MapPickerModel
    let meta: WeizhangMeta
    let toasts: ToastCenter
    let onManageAddresses: @MainActor @Sendable () -> Void
    let onPickRemark: @MainActor @Sendable () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            if let video = editor.intake.video {
                videoSection(video)
                locationSection
                infoSection
                footer
            } else if editor.intake.isImporting {
                importingSection
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.new")
    }

    // MARK: 相册导出中

    private var importingSection: some View {
        GroupedSection {
            HStack(spacing: Spacing.md) {
                ProgressView().controlSize(.small)
                Text(WeizhangMessages.importing)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weizhang.new.importing")
        }
    }

    // MARK: 三组

    private func videoSection(_ video: PickedVideo) -> some View {
        GroupedSection {
            VideoIntakeView(model: editor.intake)
                .padding(Spacing.lg)
            VideoPanelView(editor: editor, video: video, meta: meta, toasts: toasts)
                .padding(Spacing.lg)
        }
    }

    private var locationSection: some View {
        GroupedSection(WeizhangMessages.locationTitle) {
            LocationPickerView(editor: editor, map: map, ready: meta.mapReady)
                .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.location")
    }

    private var infoSection: some View {
        GroupedSection(WeizhangMessages.reportInfoTitle) {
            ReportFormView(
                editor: editor, meta: meta, toasts: toasts, onManageAddresses: onManageAddresses,
                onPickRemark: onPickRemark
            )
            .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.info")
    }

    // MARK: 保存

    /// footer 在保存按钮上面列出保存不了的原因（只有点过一次「保存」之后才有），没有原因时说视频的上传进度；
    /// 保存按钮通栏，视频传完之前它是灰的。
    private var footer: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            notes
            OneBoxButton(WeizhangMessages.save, isLoading: editor.saving, fullWidth: true) {
                Task { await editor.save() }
            }
            .disabled(!editor.uploadReady)
            .accessibilityIdentifier("weizhang.new.save")
        }
    }

    @ViewBuilder private var notes: some View {
        let problems = editor.problems
        if !problems.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(WeizhangMessages.problemsTitle)
                    .font(Typography.rowDetail.weight(.medium))
                    .foregroundStyle(.danger)
                ForEach(problems, id: \.self) { problem in
                    Text(problem)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.danger)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("weizhang.new.problems")
        } else if !editor.saveHint.isEmpty {
            Text(editor.saveHint)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.new.saveHint")
        }
    }
}
