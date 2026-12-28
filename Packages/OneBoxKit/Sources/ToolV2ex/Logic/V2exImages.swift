import Foundation

/// V2exImageURL 判定 V2EX 图片地址：自家域名继续经代理，其他域名的 https 外链由 iOS 直连。
/// 代理白名单与后端 `allowedImageURL` 和 Web 的 `images.ts` 保持一致。
public enum V2exImageURL {
    /// proxiableURL 把原始地址整理成允许经 `/api/v2ex/image` 请求的 HTTPS 地址；不允许时返回 nil。
    public static func proxiableURL(_ raw: String) -> URL? {
        guard let url = normalizedHTTPS(raw), let host = url.host?.lowercased(), isV2exHost(host) else {
            return nil
        }
        return url
    }

    /// directURL 是 iOS 详情页可直接加载的外链地址：只认 https，且排除必须走代理的 V2EX 自家域名。
    /// 与 `proxiableURL` 分开判断，代理白名单不因此放宽。
    public static func directURL(_ raw: String) -> URL? {
        guard let url = normalizedHTTPS(raw), let host = url.host?.lowercased(), !isV2exHost(host) else {
            return nil
        }
        return url
    }

    private static func normalizedHTTPS(_ raw: String) -> URL? {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return nil }
        if candidate.hasPrefix("//") { candidate = "https:\(candidate)" }
        guard let url = URL(string: candidate), url.scheme?.lowercased() == "https" else { return nil }
        guard url.user == nil, url.password == nil else { return nil }
        if let port = url.port, port != 443 { return nil }
        guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        return url
    }

    private static func isV2exHost(_ host: String) -> Bool {
        host == "v2ex.com" || host.hasSuffix(".v2ex.com")
            || host == "v2ex.co" || host.hasSuffix(".v2ex.co")
    }

    /// query 是 `GET /api/v2ex/image` 的查询项；不是允许的地址时返回 nil。
    public static func query(for raw: String) -> URLQueryItem? {
        guard let url = proxiableURL(raw) else { return nil }
        return URLQueryItem(name: "url", value: url.absoluteString)
    }

    /// safeLink 是 Markdown 链接允许打开的目标：只认带主机名的 `http`、`https` 与 `mailto`，与 Web 的 `safeHref` 一致。
    public static func safeLink(_ href: String) -> URL? {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        switch scheme {
        case "http", "https":
            guard let host = url.host, !host.isEmpty else { return nil }
            return url
        case "mailto":
            guard !url.path.isEmpty || url.absoluteString.count > "mailto:".count else { return nil }
            return url
        default:
            return nil
        }
    }
}
