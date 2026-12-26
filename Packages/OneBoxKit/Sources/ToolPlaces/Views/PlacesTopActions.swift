import OneBoxDesign
import SwiftUI

/// PlacesTopActions 是地图页右上角的悬浮玻璃按钮：平时只有「我的收藏」一枚爱心；
/// 搜到东西时它左边长出「查看全部」，两块玻璃形变着合成一块胶囊；搜索清掉后又缩回成一枚爱心。
/// 玻璃是自己画的（地图页藏起了系统导航栏，它和返回键一起摆在顶部安全区里），形变由这里的动画驱动。
struct PlacesTopActions: View {
    /// results 是「查看全部」要打开的列表；nil 是没有搜索结果，不显示。
    let results: PlaceGroup?
    let favorites: PlaceGroup
    /// open 由地图页提供：它先收起键盘再推页面。
    let open: (PlacesRoute) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    /// slotWidth 是栏上这一格的固定宽度：栏按内容宽度排版，内容一变宽就整格跳一下，形变的动画会被撕开；
    /// 格子定宽、内容靠右，动画才能在格子里从容地走完；宽度够放下「查看全部」与爱心两枚按钮。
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
                        .font(Typography.cardTitle)
                        .padding(.horizontal, Spacing.md)
                        .frame(minHeight: Metrics.minTapTarget)
                        // 玻璃挂在标签上：iOS 26 上挂在按钮外面的玻璃会把按钮的可点与无障碍框缩成文字本身。
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .glassEffectID("viewAll", in: glass)
                        .glassEffectUnion(id: "actions", namespace: glass)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PlacesCopy.viewAllLabel(count: results.itemIDs.count))
                    .accessibilityIdentifier("places.viewAll")
                }
                Button {
                    open(.group(favorites))
                } label: {
                    Image(systemName: "heart")
                        .font(Typography.icon)
                }
                // 尺寸与内容形状都设在按钮本身，iOS 26 上按钮的可点与无障碍框才覆盖整枚 44 点的圆钮。
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("favorites", in: glass)
                .glassEffectUnion(id: "actions", namespace: glass)
                .accessibilityLabel(PlacesCopy.favorites)
                .accessibilityIdentifier("places.favorites")
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: results != nil)
        }
        .foregroundStyle(.ink)
        .frame(width: Self.slotWidth, alignment: .trailing)
    }
}
