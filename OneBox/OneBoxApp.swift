import OneBoxShell
import SwiftUI

@main
struct OneBoxApp: App {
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
