import Foundation
import SwiftUI

/// remoteDesktopVisibility 是宿主提供的回调：远程桌面页出现时交 true、消失时交 false。
/// MeshRemote 不依赖 OneBox 的模块，所以经环境值让上游的远程桌面页通知宿主，方向仍由宿主决定。
private struct RemoteDesktopVisibilityKey: EnvironmentKey {
    static let defaultValue: @MainActor (Bool) -> Void = { _ in }
}

extension EnvironmentValues {
    var remoteDesktopVisibility: @MainActor (Bool) -> Void {
        get { self[RemoteDesktopVisibilityKey.self] }
        set { self[RemoteDesktopVisibilityKey.self] = newValue }
    }
}

/// MeshRemoteEntryView 是 OneBox 挂进「更多」的入口，持有 MeshRemote 自己的 AppState（服务器列表与当前连接）。
/// MeshRemote 的网络、凭据存储与界面仍全部由它自己管，OneBox 只负责把它放进导航栈。
@MainActor
public struct MeshRemoteEntryView: View {
    @State private var app = AppState()
    private let onRemoteDesktopVisibility: @MainActor (Bool) -> Void

    /// onRemoteDesktopVisibility 只在远程桌面页出现与消失时被调用；默认什么也不做，供单元测试单独构造。
    public init(onRemoteDesktopVisibility: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.onRemoteDesktopVisibility = onRemoteDesktopVisibility
    }

    public var body: some View {
        Group {
            #if DEBUG
                if usesDesktopFixture {
                    DesktopView(connection: DesktopFixture.connection, node: DesktopFixture.node)
                } else {
                    RootView()
                }
            #else
                RootView()
            #endif
        }
        .environment(app)
        .environment(\.remoteDesktopVisibility, onRemoteDesktopVisibility)
    }

    #if DEBUG
        /// usesDesktopFixture 只给界面测试在夹具模式里直接打开远程桌面页看横屏策略用；要同时打开夹具模式与这个参数。
        private var usesDesktopFixture: Bool {
            let defaults = UserDefaults.standard
            return defaults.bool(forKey: "OneBoxFixtureMode") && defaults.bool(forKey: "meshremote.openDesktop")
        }
    #endif
}

#if DEBUG
    /// DesktopFixture 造一台没有连上服务器的假设备：远程桌面页能完整出现（马上停在「未连接到服务器」），
    /// 界面测试量它的方向与返回后的竖屏，不需要真的 MeshCentral。
    @MainActor
    private enum DesktopFixture {
        static let connection = MeshServerConnection(
            profile: ServerProfile(
                displayName: "夹具服务器", host: "box.example.test", username: "me@example.test", allowSelfSigned: false))
        static let node: MeshNode = {
            let json: [String: Any] = [
                "_id": "node/example/desktop", "name": "示例设备", "conn": 1, "osdesc": "Windows 11",
            ]
            return MeshNode(json: json, meshId: "mesh/example/desktop")!
        }()
    }
#endif
