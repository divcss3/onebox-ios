import OneBoxDesign
import SwiftUI

/// PlaceBubble 是地图上的照片气泡：圆角方形缩略图、白色细边框、右上角的数量角标、底部居中指向地点的小三角。
struct PlaceBubble: View {
    let cover: MediaItem
    let count: Int

    /// 缩略图边长与白边宽度（点）。
    private let side: CGFloat = 54
    private let border: CGFloat = 3

    var body: some View {
        VStack(spacing: -1) {
            ZStack(alignment: .topTrailing) {
                MockPhotoView(cover, quality: .tiny)
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous))
                    .padding(border)
                    .background(.shade, in: RoundedRectangle(cornerRadius: Radius.thumb + border, style: .continuous))
                CountBadge(count: count)
                    .alignmentGuide(.trailing) { $0[.trailing] - 9 }
                    .alignmentGuide(.top) { $0[.top] + 9 }
            }
            BubblePointer()
                .fill(.shade)
                .overlay(BubblePointer().stroke(.shade, style: StrokeStyle(lineWidth: 2, lineJoin: .round)))
                .frame(width: 14, height: 8)
        }
        .onPhoto()
        .elevation(PlacesElevation.marker)
    }
}

/// CountBadge 是气泡右上角的胶囊数字角标：深色半透明底、白字，外圈一道白线把它从缩略图上分出来。
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(PlacesFormat.badgeCount(count))
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(.shade)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(Token.scrim.opacity(0.8), in: Capsule())
            .overlay(Capsule().stroke(.shade, lineWidth: 1.5))
            // 地图上的标记不随辅助功能字号放大：放大后角标会比缩略图还大，盖住照片。
            .dynamicTypeSize(...DynamicTypeSize.large)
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

/// LocationDot 是模拟的「当前位置」：系统定位那样的蓝点，白色描边，外面一圈缓缓扩散的光晕。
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
