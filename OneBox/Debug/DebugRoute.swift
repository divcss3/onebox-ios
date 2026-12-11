#if DEBUG
    import Foundation
    import SwiftUI

    /// DebugRoute 读调试用的启动参数：`-OneBoxOpenTool <值>` 让 App 启动后直接进入某个页面，界面测试靠它跳过前面的步骤。
    /// 只在 Debug 构建里存在。
    enum DebugRoute {
        static let galleryValue = "__gallery"

        /// openTool 是 `-OneBoxOpenTool` 后面的值，没有这个参数就是 nil。
        static var openTool: String? {
            UserDefaults.standard.string(forKey: "OneBoxOpenTool")
        }

        static var opensGallery: Bool {
            openTool == galleryValue
        }

        /// colorScheme 是 `-OneBoxColorScheme light|dark` 指定的外观，没有这个参数就跟随系统。
        /// iOS 不认 `-AppleInterfaceStyle` 这种启动参数，界面测试要在同一台模拟器上截浅色与深色，只能由 App 自己覆盖。
        static var colorScheme: ColorScheme? {
            switch UserDefaults.standard.string(forKey: "OneBoxColorScheme") {
            case "light": .light
            case "dark": .dark
            default: nil
            }
        }
    }
#endif
