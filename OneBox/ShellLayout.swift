import OneBoxShell

/// ShellLayout 在这里排出 OneBox 的标签栏：币安、基金、服务器监控三个应用，加最后一项「更多」。
/// 应用的 id 与 `ToolRegistry` 一一对应，`scripts/ios-parity.test.mjs` 守着这里没有写错的 id；
/// 成员没被授权其中某个时，外壳按注册表的顺序补满，不用在这里处理。
extension ShellLayout {
    static let onebox = ShellLayout(
        preferredTabIDs: ["binance", "fund", "monitor"],
        symbols: [
            "binance": "bitcoinsign.circle",
            "fund": "chart.line.uptrend.xyaxis",
            "monitor": "server.rack",
            "files": "folder",
            "system": "gearshape",
            "rewards": "trophy",
            "backup": "externaldrive.badge.icloud",
            "weizhang": "camera.viewfinder",
            "v2ex": "bubble.left.and.bubble.right",
            "agent": "sparkles",
            "clash": "network",
            "places": "map",
            "mesh-remote": "desktopcomputer",
        ])
}
