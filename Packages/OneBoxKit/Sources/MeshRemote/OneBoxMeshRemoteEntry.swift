import SwiftUI

/// MeshRemoteEntryView 是 OneBox 挂进「更多」的入口，持有 MeshRemote 自己的 AppState（服务器列表与当前连接）。
/// MeshRemote 的网络、凭据存储与界面仍全部由它自己管，OneBox 只负责把它放进导航栈。
@MainActor
public struct MeshRemoteEntryView: View {
    @State private var app = AppState()

    public init() {}

    public var body: some View {
        RootView()
            .environment(app)
    }
}
