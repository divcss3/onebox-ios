import SwiftUI
import Testing
import UIKit

@testable import ToolSystem

@MainActor
struct SystemTests {
    @Test("「系统管理」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: SystemRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
