import SwiftUI
import Testing
import UIKit

@testable import ToolV2ex

@MainActor
struct V2exTests {
    @Test("「V2EX」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: V2exRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
