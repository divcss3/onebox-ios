import OneBoxDesign
import SwiftUI

/// PlacesRootView 是「地点」的根视图：仿 Apple 相册「地点」的地图相册，全部是模拟数据，没有接口。
/// 它只在 iOS 上有（Web 没有对应页面，见 `docs/ios.md` 的「已知差异」），从「更多」进入，进入之后不显示底部标签栏。
public struct PlacesRootView: View {
    @State private var model = PlacesModel()

    public init() {}

    public var body: some View {
        PlacesMapPage()
            .environment(model)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tool.places.root")
    }
}
