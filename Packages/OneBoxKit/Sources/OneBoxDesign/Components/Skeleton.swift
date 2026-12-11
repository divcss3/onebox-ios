import SwiftUI

/// LoadingPlaceholder 是内容加载中的骨架：几行灰色的占位条，放在内容将要出现的位置，比一行「正在加载…」更不跳。
/// 对读屏仍是一个元素，读作「正在加载…」，标识符是 `loadState.loading`（界面测试靠它判断加载中）。
/// 占位条轻轻呼吸一阵（有限次数，不无限循环：无限的动画会让界面测试一直等不到「空闲」），系统开了「减弱动态效果」就不动。
public struct LoadingPlaceholder: View {
    private let rows: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    public init(rows: Int = 3) {
        self.rows = rows
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(0..<rows, id: \.self) { index in
                SkeletonBar(widthFraction: Self.widthFractions[index % Self.widthFractions.count])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isDimmed ? 0.45 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatCount(10, autoreverses: true)) {
                isDimmed = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LoadMessages.loading)
        .accessibilityIdentifier("loadState.loading")
    }

    /// widthFractions 让几行长短不一，像真的文字；循环使用。
    private static let widthFractions: [CGFloat] = [1, 0.82, 0.6]
}

/// SkeletonBar 是一条占位条：高度取一行正文，宽度占可用宽度的一部分。
struct SkeletonBar: View {
    let widthFraction: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: Radius.thumb / 2, style: .continuous)
                .fill(Token.shade.opacity(ShadeLevel.soft.opacity(in: colorScheme)))
                .frame(width: proxy.size.width * widthFraction)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}
