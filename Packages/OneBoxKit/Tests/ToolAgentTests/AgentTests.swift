import SwiftUI
import Testing
import UIKit

@testable import ToolAgent

@MainActor
struct AgentTests {
    @Test("「Agent」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: AgentRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
