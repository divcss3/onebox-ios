import OneBoxDesign
import SwiftUI

/// RemoteShotViewer 是举报详情里放大看一张截图原图的弹层，对应 Web 里「在新标签页查看原图」：
/// 图经登录凭据从服务器取，可以捏合、双击放大，标题下面写取自视频的哪一刻与原始分辨率。
struct RemoteShotViewer: View {
    let reportID: Int
    let shot: WeizhangReportShot

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZoomableContainer(
                label: WeizhangMessages.shotTitle(shot.seq), identifier: "weizhang.detail.shotViewer.image"
            ) {
                RemoteImage(path: WeizhangMedia.shotPath(report: reportID, seq: shot.seq), contentMode: .fit)
            }
            .background(Token.canvas)
            .navigationTitle(WeizhangMessages.shotTitle(shot.seq))
            .navigationSubtitle(
                WeizhangMessages.shotDetail(
                    time: WeizhangFormat.videoTime(shot.videoTime), width: shot.width, height: shot.height)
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
}
