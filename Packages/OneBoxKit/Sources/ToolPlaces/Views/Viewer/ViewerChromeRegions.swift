import SwiftUI
import UIKit

/// ChromeRegions 记着控件层里真正会响应触摸的几块位置（窗口坐标）：返回键、标题胶囊、缩略图条、爱心。
///
/// 为什么要记：承载 SwiftUI 的 `UIHostingController` 视图在整块铺满的范围里都自称命中，空白处的触摸也被它吞掉，
/// 下面的大图收不到单击与拖动，播放键也点不到。命中判断因此改看这里登记的位置，其余地方让给舞台。
@MainActor
final class ChromeRegions {
    private var rects: [String: CGRect] = [:]

    func set(_ id: String, _ rect: CGRect) { rects[id] = rect }

    func contains(_ point: CGPoint) -> Bool { rects.values.contains { $0.contains(point) } }
}

extension EnvironmentValues {
    @Entry var chromeRegions: ChromeRegions?
}

extension View {
    /// chromeRegion 把这个视图此刻的位置登记成「响应触摸的一块」，位置变了会自动更新。
    func chromeRegion(_ id: String) -> some View {
        modifier(ChromeRegionModifier(id: id))
    }
}

private struct ChromeRegionModifier: ViewModifier {
    let id: String
    @Environment(\.chromeRegions) private var regions

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            regions?.set(id, $0)
        }
    }
}

/// ChromeContainerView 装着承载控件层的 hosting 视图，只在登记过的几块位置里才让触摸落进去，其余位置当作透明、
/// 交给它下面的视图（大图、播放键与舞台自己的手势）。
final class ChromeContainerView: UIView {
    var regions: ChromeRegions?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let regions, regions.contains(convert(point, to: nil)) else { return nil }
        return super.hitTest(point, with: event)
    }
}
