import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ReportDetailView 是一条举报的详情弹层，对应 Web 的 `ReportDetail.vue`：标题是车牌与举报类型，
/// 下面依次是状态、保存下来的视频（上游收到的就是这一段）、三张截图（点开看原图）与各项信息。
/// 从举报记录点进来时，状态以上游的审核结果为准，并补上上游才知道的编号、时间与未通过的原因。
struct ReportDetailView: View {
    let detail: WeizhangDetail
    let context: ToolContext
    let onEdit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var video: ReportVideoModel
    @State private var videoRequests = 0
    @State private var enlarged: WeizhangReportShot?

    init(detail: WeizhangDetail, context: ToolContext, onEdit: @escaping () -> Void = {}) {
        self.detail = detail
        self.context = context
        self.onEdit = onEdit
        _video = State(
            initialValue: ReportVideoModel(reportID: detail.report.id, api: LiveWeizhangAPI(client: context.api)))
    }

    private var report: WeizhangReport { detail.report }

    var body: some View {
        NavigationStack {
            PageScaffold(spacing: Spacing.lg) {
                StatusBadgeView(status: WeizhangPresentation.detailStatus(for: report, record: detail.record))
                    .padding(.horizontal, Spacing.lg)
                    .accessibilityIdentifier("weizhang.detail.status")
                ReportVideoView(model: video) { videoRequests += 1 }
                shots
                rows
            }
            .navigationTitle(WeizhangMessages.detailTitle(plate: report.carNum, type: report.reportTypeLabel))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.detail.close")
                }
                if WeizhangPresentation.canEdit(report) {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(WeizhangMessages.edit, action: onEdit)
                            .accessibilityIdentifier("weizhang.detail.edit")
                    }
                }
            }
            .sheet(item: $enlarged) { RemoteShotViewer(reportID: report.id, shots: report.shots, shot: $0) }
        }
        // 打开详情不下载视频，点播放（或失败后重试）才递增编号触发下载；
        // 详情关掉时这个任务随视图一起取消，下载到一半的丢掉。
        .task(id: videoRequests) {
            guard videoRequests > 0 else { return }
            await video.load()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.detail")
    }

    // MARK: 截图

    private var shots: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            ForEach(report.shots) { shot in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Button {
                        enlarged = shot
                    } label: {
                        // 框的大小由 16:9 定死，图只管填满再裁掉多余的。
                        Color.clear
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .overlay {
                                RemoteImage(
                                    path: WeizhangMedia.shotPath(report: report.id, seq: shot.seq), contentMode: .fill)
                            }
                            .clipShape(.rect(cornerRadius: Radius.thumb))
                            .overlay {
                                RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
                                    .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(WeizhangMessages.shotEnlarge(shot.seq))
                    .accessibilityIdentifier("weizhang.detail.shot.\(shot.seq)")
                    Text(WeizhangFormat.videoTime(shot.videoTime))
                        .font(Typography.rowDetail)
                        .monospacedDigit()
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("weizhang.detail.shot.\(shot.seq).time")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: 各项信息

    private var rows: some View {
        GroupedSection {
            ForEach(WeizhangPresentation.detailRows(for: report, record: detail.record)) { row in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(row.label)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("weizhang.detail.row.\(row.key.rawValue).label")
                    Text(row.value)
                        .font(Typography.rowTitle)
                        .foregroundStyle(row.isDanger ? Token.danger : Token.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("weizhang.detail.row.\(row.key.rawValue)")
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.detail.rows")
    }
}
