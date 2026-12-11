import OneBoxDesign
import SwiftUI
import Testing
import UIKit

@testable import ToolFiles

@MainActor
struct FilesTests {
    @Test("「文件管理」的根视图能被托管并加载出视图")
    func rootViewIsHostable() {
        let host = UIHostingController(rootView: FilesRootView().environment(\.toolContext, nil))
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
