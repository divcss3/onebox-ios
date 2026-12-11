import SwiftUI
import Testing
import UIKit

@testable import ToolWeizhang

@MainActor
struct WeizhangTests {
    @Test("「违章举报」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: WeizhangRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
