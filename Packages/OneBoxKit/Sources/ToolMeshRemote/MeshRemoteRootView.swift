import MeshRemote
import OneBoxDesign
import SwiftUI

/// MeshRemoteRootView 是「更多」里推入的 MeshRemote 页：单层薄壳，业务流程全部沿用 MeshRemote 自己的根视图。
/// 它只把远程桌面页自己的出现/消失转交给方向控制器，别处一律强制竖屏。
public struct MeshRemoteRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        MeshRemoteEntryView { visible in
            context?.orientation.setAllowsLandscape(visible)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.mesh-remote.root")
    }
}
