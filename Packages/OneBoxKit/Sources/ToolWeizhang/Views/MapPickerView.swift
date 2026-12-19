import OneBoxDesign
import SwiftUI

/// MapPickerView 是静态地图的取景框，对应 Web `StaticMapPicker.vue` 里地图那一块：
/// 已显示的旧图按眼前的视图摆好，手指拖动、捏合时它跟着走，松手之后新图取回来再换上去；标记属于地点，跟着地图走、大小不变。
/// 手势的判断都在 `MapPickerModel`，这里只摆画面、挡住失败时的触摸、把读屏的操作接到模型上。
struct MapPickerView: View {
    let model: MapPickerModel

    /// frameHeight 与 Web 一致：屏幕高度的六成，夹在 20 到 34 rem（320 到 544 点）之间；大字号不改变它，地图不是文字。
    private static let minHeight = 320.0
    private static let maxHeight = 544.0
    private static let heightShare = 0.6
    /// pinHeight 是标记的高度：尖端落在地点上，所以画的时候要往上抬一个自己的高度。
    private static let pinHeight = 32.0

    var body: some View {
        ZStack {
            // 图比取景框大（放大、拖动时更是如此）：它只能画在底色上面，不能参与布局，不然整张卡片都会被撑宽。
            Token.shade.opacity(0.04)
                .overlay {
                    if let placement = model.imagePlacement, let shown = model.shown {
                        Image(uiImage: shown.image)
                            .resizable()
                            .frame(width: placement.width, height: placement.height)
                            .scaleEffect(placement.scale)
                            .offset(x: placement.translation.x, y: placement.translation.y)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if let marker = model.markerOffset { pin(at: marker) }
            surface
            if model.showsLoading { loading }
            if model.failed { failure }
        }
        .containerRelativeFrame(.vertical) { height, _ in
            min(Self.maxHeight, max(Self.minHeight, height * Self.heightShare))
        }
        .clipShape(.rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1)
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { model.frameChanged(width: $0.width, height: $0.height) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.map.frame")
    }

    // MARK: 触摸层与读屏操作

    /// surface 是整张地图作为一个控件：读屏软件读到的是「地图」加现在的缩放级别，
    /// 上下滑动调缩放，「操作」菜单里挪地图，双击选取地图正中的位置；它们对应 Web 的方向键、加减号与回车。
    private var surface: some View {
        MapTouchSurface(model: model)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(WeizhangMessages.mapLabel)
            .accessibilityValue(WeizhangMessages.mapZoomValue(Int(model.zoom.rounded())))
            .accessibilityHint(WeizhangMessages.mapChooseCenter)
            .accessibilityIdentifier("weizhang.map")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.zoomStep(1)
                case .decrement: model.zoomStep(-1)
                @unknown default: break
                }
            }
            .accessibilityAction { model.chooseCenter() }
            .accessibilityAction(named: Text(WeizhangMessages.mapMoveUp)) { model.nudge(.up) }
            .accessibilityAction(named: Text(WeizhangMessages.mapMoveDown)) { model.nudge(.down) }
            .accessibilityAction(named: Text(WeizhangMessages.mapMoveLeft)) { model.nudge(.left) }
            .accessibilityAction(named: Text(WeizhangMessages.mapMoveRight)) { model.nudge(.right) }
            .accessibilityAction(named: Text(WeizhangMessages.mapZoomIn)) { model.zoomStep(1) }
            .accessibilityAction(named: Text(WeizhangMessages.mapZoomOut)) { model.zoomStep(-1) }
    }

    // MARK: 标记、加载与失败

    private func pin(at marker: MapPixel) -> some View {
        Image(systemName: "mappin")
            .resizable()
            .scaledToFit()
            .frame(width: Self.pinHeight, height: Self.pinHeight)
            .foregroundStyle(.danger)
            .offset(x: marker.x, y: marker.y - Self.pinHeight / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var loading: some View {
        Text(WeizhangMessages.mapLoading)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .allowsHitTesting(false)
            .accessibilityIdentifier("weizhang.map.loading")
    }

    /// failure 在第一张图都没取回来时盖满整个框；已经有图时只在底部提示一条，旧图留着，用户还能接着用。
    /// 这一块自己是实心的，触摸落在它上面不会漏给下面的地图：点「重试」不该变成点选或拖动。
    @ViewBuilder private var failure: some View {
        let coversAll = model.shown == nil
        let content = VStack(spacing: Spacing.md) {
            Text(WeizhangMessages.mapFailed)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
            OneBoxButton(WeizhangMessages.retry, variant: .secondary, size: .small) { model.retry() }
                .accessibilityIdentifier("weizhang.map.retry")
        }
        if coversAll {
            content
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Token.surface)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("weizhang.map.failed")
        } else {
            content
                .padding(Spacing.sm)
                .frame(maxWidth: .infinity)
                .background(Token.surface, in: .rect(cornerRadius: Radius.control))
                .elevation(Shadow.card)
                .padding(Spacing.md)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("weizhang.map.failed")
        }
    }
}
