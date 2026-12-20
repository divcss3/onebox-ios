import OneBoxDesign
import SwiftUI

extension View {
    /// onPhoto 让一块东西在两种主题下都按「放在照片上」的样子画：强制深色外观，于是 `shade` 恒为白、`scrim` 恒为黑。
    /// 地图气泡的白边与数量字、缩略图角上的视频时长，都要在照片这种任意颜色的底上保持白色，不能随系统变成黑的。
    func onPhoto() -> some View {
        environment(\.colorScheme, .dark)
    }
}

/// PlacesElevation 是地图气泡下的阴影：比卡片的 `Shadow.card` 浓得多，浅色的地图上白边的气泡才托得出来。
enum PlacesElevation {
    static let marker = Elevation(x: 0, y: 3, blur: 10, light: 0.3, dark: 0.6)
}

/// BubbleShape 是气泡的整块白底：圆角方形卡片，底边正中连着一个朝下的小三角。
/// 白底是一整条形状、只填一次，三角就不会在卡片的白边下面露出自己的描边或接缝。
struct BubbleShape: Shape {
    /// side 是卡片（含白边）的边长：气泡的宽与卡片的高都是它。
    let side: CGFloat
    /// pointerWidth 与 pointerHeight 是底部小三角的底宽与露在卡片外的高度。
    var pointerWidth: CGFloat = 14
    var pointerHeight: CGFloat = 8
    var cornerRadius: CGFloat = Radius.control

    func path(in rect: CGRect) -> Path {
        let card = CGRect(x: rect.minX, y: rect.minY, width: side, height: side)
        var path = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: card)
        // 三角的底边落在卡片的底边上：两段在同一条填充路径里，不是两块分开的图形，填色时不会出现接缝。
        let baseY = card.maxY
        path.move(to: CGPoint(x: card.midX - pointerWidth / 2, y: baseY))
        path.addLine(to: CGPoint(x: card.midX + pointerWidth / 2, y: baseY))
        path.addLine(to: CGPoint(x: card.midX, y: card.maxY + pointerHeight))
        path.closeSubpath()
        return path
    }
}

/// GlassCapsuleButtonStyle 是胶囊形的悬浮玻璃按钮（详情页顶部的地点与时间标题）：与 `.floating` 同一套玻璃与按压反馈，只是形状不同。
struct GlassCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.ink)
            .frame(minHeight: Metrics.minTapTarget)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}
