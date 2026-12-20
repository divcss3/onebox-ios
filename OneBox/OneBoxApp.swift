import OneBoxDesign
import OneBoxShell
import SwiftUI
import UIKit

/// OneBoxAppDelegate 只回答系统的屏幕方向询问：默认锁竖屏，只有远程桌面页经 `OrientationController` 放开时才允许横屏。
@MainActor
final class OneBoxAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        OrientationController.shared.supportedOrientations
    }
}

@main
struct OneBoxApp: App {
    @UIApplicationDelegateAdaptor(OneBoxAppDelegate.self) private var appDelegate
    @State private var launch = Launch.make()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
                Group {
                    if DebugRoute.opensGallery {
                        DesignGallery()
                    } else {
                        root
                    }
                }
                .preferredColorScheme(DebugRoute.colorScheme)
            #else
                root
            #endif
        }
    }

    private var root: some View {
        AppRoot(
            auth: launch.auth, tools: launch.tools, layout: .onebox, appVersion: AppInfo.version,
            openToolID: launch.openToolID)
    }
}
