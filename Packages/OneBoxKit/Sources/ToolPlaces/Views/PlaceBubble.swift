import OneBoxDesign
import SwiftUI

/// PlaceBubble 是地图上的照片气泡，样子照 iOS 26 系统相册的地图：圆角方形的大缩略图，一圈细细的白边，
/// 底部居中一个与白边连成一体的指向地点的小三角；一个气泡里不止一项时，数量用白色小字写在照片的左下角，没有底，也没有角标。
struct PlaceBubble: View {
    let cover: MediaItem
    let count: Int

    /// 缩略图边长与白边宽度（点）：整张卡片约 82 点宽，`PlacesModel.bubbleGap` 按它留间距；底部的小三角另占 8 点高。
    private let side: CGFloat = 76
    private let border: CGFloat = 3
    private let pointerHeight: CGFloat = 8

    /// cardSide 是含白边的圆角方形卡片的边长。
    private var cardSide: CGFloat { side + border * 2 }

    var body: some View {
        VStack(spacing: 0) {
            // 白边的外圈与缩略图的圆角同心（外圈 16、里面少一个边宽），边宽处才是等宽的一圈。
            PlacesThumb(item: cover)
                .frame(width: side, height: side)
                .overlay(alignment: .bottom) { countLabel }
                .clipShape(RoundedRectangle(cornerRadius: Radius.control - border, style: .continuous))
                .padding(border)
            Color.clear.frame(width: cardSide, height: pointerHeight)
        }
        .background {
            BubbleShape(side: cardSide, pointerHeight: pointerHeight).fill(.shade)
        }
        .onPhoto()
        // 白边、缩略图与三角合成一层再投影，三角与卡片之间不会露出各自投下的阴影。
        .compositingGroup()
        .elevation(PlacesElevation.marker)
    }

    /// countLabel 是照片底边上、靠左的数量：白字直接落在照片上，垫一层很淡的黑色渐变（和网格里视频的时长同一做法），
    /// 亮的照片上也读得清。
    @ViewBuilder private var countLabel: some View {
        if let text = PlacesFormat.bubbleCount(count) {
            Text(text)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(.shade)
                // 地图上的标记不随辅助功能字号放大：放大后数字会比缩略图还大，盖住照片。
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.leading, Spacing.sm)
                .padding(.bottom, Spacing.xs)
                .padding(.top, Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [Token.scrim.opacity(0), Token.scrim.opacity(0.32)], startPoint: .top,
                        endPoint: .bottom))
        }
    }
}

/// BubbleButtonStyle 给气泡一个按下去略缩小的反馈。
struct BubbleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1, anchor: .bottom)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// LocationDot 是「当前位置」：系统定位那样的蓝点，白色描边，外面一圈缓缓扩散的光晕。
struct LocationDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Token.accent.opacity(0.28))
                .frame(width: 44, height: 44)
                .scaleEffect(pulsing ? 1.5 : 0.5)
                .opacity(pulsing ? 0 : 1)
            Circle().fill(.shade).frame(width: 22, height: 22).onPhoto()
                .elevation(PlacesElevation.marker)
            Circle().fill(Token.accent).frame(width: 15, height: 15)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulsing = true }
        }
        .accessibilityElement()
        .accessibilityLabel("我的位置")
        .accessibilityIdentifier("places.locationDot")
    }
}
