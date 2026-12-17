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

/// BubblePointer 是气泡底部居中指向地点的小三角，尖朝下。
struct BubblePointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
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
