import OneBoxDesign
import SwiftUI

/// ViewerTopBar 是详情页顶部的悬浮栏：左边圆形玻璃返回键，中间两行的胶囊标题（地点加粗、时间小字），右边什么也没有。
struct ViewerTopBar: View {
    let title: String
    let time: String
    let onBack: () -> Void
    let onInfo: () -> Void

    var body: some View {
        ZStack {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold))
                }
                .buttonStyle(.floating)
                .chromeRegion("back")
                .accessibilityLabel(PlacesCopy.back)
                .accessibilityIdentifier("places.viewer.back")
                Spacer()
            }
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
            // 两侧各让出返回键的宽度，标题才在屏幕正中，也不会压到返回键。
            .padding(.horizontal, Metrics.minTapTarget + Spacing.lg)
            .accessibilityLabel("\(title)，\(time)")
            .accessibilityHint(PlacesCopy.showInfo)
            .accessibilityIdentifier("places.viewer.title")
        }
        .padding(.horizontal, Spacing.lg)
    }
}

/// ViewerFavoriteButton 是详情页底部唯一的功能按钮：悬浮的玻璃爱心，点一下在实心红心与空心之间切换。
struct ViewerFavoriteButton: View {
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .font(.title2)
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
