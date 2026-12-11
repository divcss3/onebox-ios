import Foundation

/// AppInfo 是 App 自己的版本信息，页脚拿它与服务器版本并排显示。
enum AppInfo {
    /// version 是 `CFBundleShortVersionString`；读不到（不应发生）显示 `dev`。
    static var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"
    }
}
