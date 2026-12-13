import Foundation

/// AppInfo 是 App 自己的版本信息，页脚拿它与服务器版本并排显示。
enum AppInfo {
    /// 页脚用的完整版本 `V年.月.日.构建号`；占位 `0.0.0` 或读不到时显示 `dev`。
    static var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        guard let short, short != "0.0.0", let build, !build.isEmpty else { return "dev" }
        return "V\(short).\(build)"
    }
}
