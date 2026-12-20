import Foundation
import SwiftUI

/// RemoteDesktopOrientationRelay 让远程桌面页直接通知宿主自己出现了还是消失了：方向仍由宿主决定，
/// 用稳定的回调对象而不是环境值，是因为推入的页面挂在外壳的导航栈上，根视图设的环境值传不过去。
@MainActor
final class RemoteDesktopOrientationRelay {
    static let shared = RemoteDesktopOrientationRelay()
    var onChange: (@MainActor (Bool) -> Void)?

    func report(_ visible: Bool) {
        onChange?(visible)
    }
}

/// MeshRemoteEntryView 是 OneBox 挂进「更多」的入口，持有 MeshRemote 自己的 AppState（服务器列表与当前连接）。
/// MeshRemote 的网络、凭据存储与界面仍全部由它自己管，OneBox 只负责把它放进导航栈。
@MainActor
public struct MeshRemoteEntryView: View {
    @State private var app = AppState()

    /// onRemoteDesktopVisibility 只在远程桌面页出现与消失时被调用；默认什么也不做，供单元测试单独构造。
    public init(onRemoteDesktopVisibility: @escaping @MainActor (Bool) -> Void = { _ in }) {
        RemoteDesktopOrientationRelay.shared.onChange = onRemoteDesktopVisibility
    }

    public var body: some View {
        Group {
            #if DEBUG
                if usesDesktopFixture {
                    DesktopFixtureRoot()
                } else {
                    RootView()
                }
            #else
                RootView()
            #endif
        }
        .environment(app)
    }

    #if DEBUG
        /// usesDesktopFixture 只给界面测试在夹具模式里停在夹具设备页、再经 NavigationLink 推入远程桌面页看横屏策略用；
        /// 要同时打开夹具模式与这个参数。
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

    /// DesktopFixtureRoot 先把远程桌面页放在 NavigationLink 的推入位置，再让界面测试点进去：
    /// 真实入口就是推入页面，直接把它当根视图测不出环境值传不过去的问题。
    @MainActor
    private struct DesktopFixtureRoot: View {
        var body: some View {
            List {
                NavigationLink {
                    DesktopView(connection: DesktopFixture.connection, node: DesktopFixture.node)
                } label: {
                    Text("打开远程桌面")
                }
                .accessibilityIdentifier("meshremote.fixture.openDesktop")
            }
            .navigationTitle("夹具设备")
        }
    }
#endif
