import MeshRemote
import OneBoxDesign
import SwiftUI

/// MeshRemoteRootView 是「更多」里推入的 MeshRemote 页：单层薄壳，业务流程全部沿用 MeshRemote 自己的根视图。
/// 它只把「远程桌面页是否在屏幕上」与「More 标签是否正在显示」合起来交给方向控制器，别处一律强制竖屏。
public struct MeshRemoteRootView: View {
    @Environment(\.toolContext) private var context
    @Environment(\.toolIsActive) private var toolIsActive
    @State private var remoteDesktopVisible = false

    public init() {}

    public var body: some View {
        MeshRemoteEntryView { visible in
            remoteDesktopVisible = visible
        }
        .onChange(of: allowsLandscape, initial: true) { _, allowed in
            context?.orientation.setAllowsLandscape(allowed)
        }
        .onDisappear {
            context?.orientation.setAllowsLandscape(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.mesh-remote.root")
    }

    private var allowsLandscape: Bool {
        toolIsActive && remoteDesktopVisible
    }
}
