import Foundation

/// WeizhangMedia 是举报保存下来的视频与截图的地址，口径与 Web `api.ts` 的 `videoUrl`、`shotUrl` 一致：
/// 路径都在 `/api` 之后，要带登录凭据才取得到，所以由 `APIClient` 取，不交给系统的 `AsyncImage` 或带地址的播放器。
public enum WeizhangMedia {
    /// videoPath 是这条举报已截取的视频：保存下来的就是要提交的那一段。
    public static func videoPath(report id: Int) -> String {
        "/weizhang/reports/\(id)/video"
    }

    /// shotPath 是这条举报的第 `seq` 张截图（原图），`seq` 从 1 起。
    public static func shotPath(report id: Int, seq: Int) -> String {
        "/weizhang/reports/\(id)/shots/\(seq)"
    }
}
