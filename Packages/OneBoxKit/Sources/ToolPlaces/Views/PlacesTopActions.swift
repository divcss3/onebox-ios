import OneBoxDesign
import SwiftUI

/// PlacesTopActions 是地图页右上角（导航栏里）的玻璃按钮：平时只有「我的收藏」一枚爱心；
/// 搜到东西时它左边长出「查看全部」，两块玻璃形变着合成一块胶囊；搜索清掉后又缩回成一枚爱心。
/// 玻璃是自己画的（调用处用 `sharedBackgroundVisibility(.hidden)` 关掉系统给栏上按钮垫的底），形变才由这里的动画驱动。
struct PlacesTopActions: View {
    /// results 是「查看全部」要打开的列表；nil 是没有搜索结果，不显示。
    let results: PlaceGroup?
    let favorites: PlaceGroup
    /// open 由地图页提供：它先收起键盘再推页面。
    let open: (PlacesRoute) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    /// slotWidth 是栏上这一格的固定宽度：栏按内容宽度排版，内容一变宽就整格跳一下，形变的动画会被撕开；
    /// 格子定宽、内容靠右，动画才能在格子里从容地走完。比字号封顶（xxxLarge）时「查看全部」加爱心的宽度（约 173 点）多留一些，
    /// 差一点点「查看全部」就会被截成「查看…」。
    private static let slotWidth: CGFloat = 184

    var body: some View {
        GlassGroup(spacing: Spacing.md) {
            HStack(spacing: 0) {
                if let results {
                    Button {
                        open(.group(results))
                    } label: {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "square.grid.2x2")
                            Text(PlacesCopy.viewAll).lineLimit(1)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Spacing.md)
                        .frame(minHeight: Metrics.minTapTarget)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("viewAll", in: glass)
                    .glassEffectUnion(id: "actions", namespace: glass)
                    .accessibilityLabel(PlacesCopy.viewAllLabel(count: results.itemIDs.count))
                    .accessibilityIdentifier("places.viewAll")
                }
                Button {
                    open(.group(favorites))
                } label: {
                    Image(systemName: "heart")
                        .font(.title3)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("favorites", in: glass)
                .glassEffectUnion(id: "actions", namespace: glass)
                .accessibilityLabel(PlacesCopy.favorites)
                .accessibilityIdentifier("places.favorites")
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: results != nil)
        }
        .foregroundStyle(.ink)
        // 悬浮在地图上的按钮不随辅助功能字号放大：放大后「查看全部」会把返回键挤走。
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: Self.slotWidth, alignment: .trailing)
    }
}
