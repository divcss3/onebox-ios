import SwiftUI
import Testing
import UIKit

@testable import ToolMonitor

@MainActor
struct MonitorTests {
    @Test("「服务器监控」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: MonitorRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
