import SwiftUI
import Testing
import UIKit

@testable import ToolRewards

@MainActor
struct RewardsTests {
    @Test("「微软积分」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: RewardsRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
