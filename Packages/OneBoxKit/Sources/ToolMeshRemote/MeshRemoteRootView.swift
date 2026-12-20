import MeshRemote
import SwiftUI

/// MeshRemoteRootView 是「更多」里推入的 MeshRemote 页：单层薄壳，业务流程全部沿用 MeshRemote 自己的根视图。
public struct MeshRemoteRootView: View {
    public init() {}

    public var body: some View {
        MeshRemoteEntryView()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tool.mesh-remote.root")
    }
}
