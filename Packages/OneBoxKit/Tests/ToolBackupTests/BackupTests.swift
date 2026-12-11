import SwiftUI
import Testing
import UIKit

@testable import ToolBackup

@MainActor
struct BackupTests {
    @Test("「异地备份」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: BackupRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
