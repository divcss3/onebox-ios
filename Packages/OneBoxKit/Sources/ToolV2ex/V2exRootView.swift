import OneBoxCore
import OneBoxDesign
import SwiftUI

/// V2exRootView 是「V2EX」在 iOS 上的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct V2exRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                V2exPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.v2ex.root")
    }
}
