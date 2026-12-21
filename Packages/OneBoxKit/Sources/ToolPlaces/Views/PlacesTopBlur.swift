import OneBoxDesign
import SwiftUI

/// PlacesTopBlur 是地图页顶部状态栏那一条的渐进模糊：只在状态栏高度内（约 64 点）由浓到淡，
/// 返回键与爱心的背后不垫任何底，地图保持清晰。地图自己铺到屏幕顶端，这一层只盖住状态栏。
struct PlacesTopBlur: View {
    /// height 是整个模糊层的高度（点）：顶部一段保持完整模糊，到状态栏下沿全部淡完。
    static let height: CGFloat = 64

    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: Token.shade, location: 0),
                        .init(color: Token.shade, location: 0.35),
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
