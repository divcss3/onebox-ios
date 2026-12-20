import SwiftUI
import Testing
import ToolMeshRemote

/// 根视图能被构造就够了：MeshRemote 自己的协议与解析由 MeshRemoteTests 守着。
@Test @MainActor func rootViewBuilds() {
    _ = MeshRemoteRootView()
}
