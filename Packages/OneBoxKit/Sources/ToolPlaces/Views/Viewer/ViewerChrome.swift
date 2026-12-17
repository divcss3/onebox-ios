import OneBoxDesign
import SwiftUI

/// ViewerTopBar 是详情页顶部的悬浮栏：左边圆形玻璃返回键，中间两行的胶囊标题（地点加粗、时间小字），右边是同样大小的爱心。
struct ViewerTopBar: View {
    let title: String
    let time: String
    let isFavorite: Bool
    let onBack: () -> Void
    let onInfo: () -> Void
    let onFavorite: () -> Void

    var body: some View {
        ZStack {
            HStack {
                Button(action: onBack) {
                    ViewerCircleGlyph(systemName: "chevron.left")
                }
                .buttonStyle(.floating)
                .chromeRegion("back")
                .accessibilityLabel(PlacesCopy.back)
                .accessibilityIdentifier("places.viewer.back")
                Spacer()
                ViewerFavoriteButton(isFavorite: isFavorite, action: onFavorite)
                    .chromeRegion("favorite")
            }
            // 两个圆钮也封顶在最大的普通字号：圆随字号变大，放大到辅助功能档，爱心那一侧就会压到中间的标题胶囊。
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Button(action: onInfo) {
                VStack(spacing: 1) {
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(time).font(.caption).foregroundStyle(.inkSoft).lineLimit(1)
                }
                .minimumScaleFactor(0.75)
                .padding(.horizontal, Spacing.xl)
                .padding(.vertical, Spacing.sm)
                // 悬浮在照片上的标题胶囊两侧只剩很窄的位置，字号放大到辅助功能档也放不下，封顶在最大的普通字号。
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .buttonStyle(GlassCapsuleButtonStyle())
            .chromeRegion("title")
            // 两侧各让出一个圆钮的宽度，标题才在屏幕正中，也不会压到返回键与爱心。
            .padding(.horizontal, Metrics.minTapTarget + Spacing.lg)
            .accessibilityLabel("\(title)，\(time)")
            .accessibilityHint(PlacesCopy.showInfo)
            .accessibilityIdentifier("places.viewer.title")
        }
        .padding(.horizontal, Spacing.lg)
    }
}

/// ViewerFavoriteButton 是详情页右上角唯一的功能按钮：悬浮的玻璃爱心，点一下在实心红心与空心之间切换。
struct ViewerFavoriteButton: View {
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ViewerCircleGlyph(systemName: isFavorite ? "heart.fill" : "heart")
                .foregroundStyle(isFavorite ? Token.danger : Token.ink)
                .symbolEffect(.bounce, value: isFavorite)
        }
        .buttonStyle(.floating)
        .haptic(.light, trigger: isFavorite)
        .accessibilityLabel(isFavorite ? PlacesCopy.unfavorite : PlacesCopy.favorite)
        .accessibilityIdentifier("places.viewer.favorite")
        .accessibilityValue(isFavorite ? "已收藏" : "未收藏")
    }
}

/// ViewerCircleGlyph 是顶栏两个圆钮里的图标：装进同样大的方框。返回键的箭头窄、爱心宽，
/// 不框起来的话悬浮按钮样式会按图标的宽度撑圆，两个钮一大一小；方框随字号一起放大。
private struct ViewerCircleGlyph: View {
    let systemName: String
    @ScaledMetric(relativeTo: .title3) private var box: CGFloat = 20

    var body: some View {
        Image(systemName: systemName)
            .font(.title3.weight(.semibold))
            .frame(width: box, height: box)
    }
}
