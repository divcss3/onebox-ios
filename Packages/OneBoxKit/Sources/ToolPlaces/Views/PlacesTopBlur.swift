import OneBoxDesign
import SwiftUI

/// PlacesTopBlur 是地图页顶部状态栏那一条的渐进模糊：状态栏高度里是完整的薄材质，往下再淡出，
/// 返回键与爱心的背后不垫整块底。地图自己铺到屏幕顶端，这一层只盖住状态栏与紧挨着它的一小段。
struct PlacesTopBlur: View {
    /// height 是整个模糊层的高度（点）：前 58% 保持完整模糊（盖住约 60 点的状态栏），余下向下淡到透明。
    static let height: CGFloat = 104

    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: Token.shade, location: 0),
                        .init(color: Token.shade, location: 0.58),
                        .init(color: Token.shade.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
