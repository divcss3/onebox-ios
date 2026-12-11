import Foundation

/// RewardsRelease 是脚本新版本提示的判断，口径对应 Web 的 `release.ts` 与 `ServiceCard.vue`。
public enum RewardsRelease {
    /// Mode 是版本提示的四种说法：有更新、已最新、只知道最新是哪一版、尚未检测。
    public enum Mode: Sendable, Equatable { case pending, update, current, latestOnly }

    /// repoPrefix 是允许跳转的发布页所在的仓库。
    static let repoPrefix = "https://github.com/TheNetsky/Microsoft-Rewards-Script/"

    /// safeURL 只允许跳转到该仓库下的发布页，其它地址当没有链接：地址来自服务器转述的 GitHub 响应，不能让页面去点任意地址。
    public static func safeURL(_ url: String) -> URL? {
        url.hasPrefix(repoPrefix) ? URL(string: url) : nil
    }

    public static func mode(of release: Release) -> Mode {
        if release.latest.isEmpty, release.checkedAt.isEmpty { return .pending }
        switch release.updateAvailable {
        case true?: return .update
        case false?: return .current
        case nil: return release.latest.isEmpty ? .pending : .latestOnly
        }
    }
}
