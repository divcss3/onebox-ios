import SwiftUI
import Testing
import UIKit

@testable import ToolFund

@MainActor
struct FundTests {
    @Test("「基金」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: FundRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
