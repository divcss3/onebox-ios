import SwiftUI
import Testing
import UIKit

@testable import ToolBinance

@MainActor
struct BinanceTests {
    @Test("「币安」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: BinanceRootView())
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
