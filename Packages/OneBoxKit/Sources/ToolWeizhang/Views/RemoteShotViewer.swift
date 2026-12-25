import OneBoxDesign
import SwiftUI

/// RemoteShotViewer 是举报详情里放大看截图原图的弹层，对应 Web 里「在新标签页查看原图」：
/// 图经登录凭据从服务器取，左右滑动换同一条举报的其他截图，捏合、双击放大；
/// 标题下面写取自视频的哪一刻与原始分辨率。放大着的时候翻页停用，单指拖动归图片平移。
struct RemoteShotViewer: View {
    let reportID: Int
    let shots: [WeizhangReportShot]
    private let initialSeq: Int
    @State private var currentSeq: Int?
    /// zoomedSeq 是此刻放大着的截图编号；有它时横向翻页关掉，免得放大的图被滑走。
    @State private var zoomedSeq: Int?

    @Environment(\.dismiss) private var dismiss

    init(reportID: Int, shots: [WeizhangReportShot], shot: WeizhangReportShot) {
        self.reportID = reportID
        let all = shots.isEmpty ? [shot] : shots
        self.shots = all
        self.initialSeq = (all.first { $0.seq == shot.seq } ?? all[0]).seq
    }

    private var current: WeizhangReportShot {
        shots.first { $0.seq == (currentSeq ?? initialSeq) } ?? shots[0]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollViewReader { scroller in
                    ScrollView(.horizontal) {
                        // 截图最多三张，不惰性：打开时要立刻按 id 跳到点开的那一张，也能把它摆在眼前。
                        HStack(spacing: 0) {
                            ForEach(shots) { shot in
                                ZoomableContainer(
                                    label: WeizhangMessages.shotTitle(shot.seq),
                                    identifier: identifier(for: shot),
                                    onZoomChange: { zoomed in
                                        if zoomed {
                                            zoomedSeq = shot.seq
                                        } else if zoomedSeq == shot.seq {
                                            zoomedSeq = nil
                                        }
                                    }
                                ) {
                                    RemoteImage(
                                        path: WeizhangMedia.shotPath(report: reportID, seq: shot.seq), contentMode: .fit
                                    )
                                }
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .id(shot.seq)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $currentSeq, anchor: .center)
                    .scrollDisabled(zoomedSeq != nil)
                    // 打开时停在点的那一张：等这一帧排好版、翻页视图挂上之后再设 id 与滚动位置（写在 init 里不会滚过去）。
                    .task {
                        guard currentSeq == nil else { return }
                        await Task.yield()
                        guard currentSeq == nil else { return }
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            currentSeq = initialSeq
                            scroller.scrollTo(initialSeq, anchor: .center)
                        }
                    }
                }
            }
            .background(Token.canvas)
            .navigationTitle(WeizhangMessages.shotTitle(current.seq))
            .navigationSubtitle(
                WeizhangMessages.shotDetail(
                    time: WeizhangFormat.videoTime(current.videoTime), width: current.width, height: current.height)
            )
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.detail.shotViewer.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.detail.shotViewer")
    }

    /// identifier 只把当前这张叫通用的名字，界面测试按它取当前图；两边的页各用自己的编号，免得同一标识出现多次。
    /// 初值还没设上时也都不叫通用名，测试会等到第一张出现之后再操作。
    private func identifier(for shot: WeizhangReportShot) -> String {
        guard let currentSeq else { return "weizhang.detail.shotViewer.image.\(shot.seq)" }
        return shot.seq == currentSeq
            ? "weizhang.detail.shotViewer.image" : "weizhang.detail.shotViewer.image.\(shot.seq)"
    }
}
