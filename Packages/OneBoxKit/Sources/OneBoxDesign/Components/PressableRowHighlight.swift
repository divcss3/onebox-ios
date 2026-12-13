import SwiftUI

/// PressableRowSurface 是分组列表行的按下高亮：显式用直角矩形填色，不依赖 SwiftUI 对 `ShapeStyle` 背景的默认容器形状
/// （iOS 26 上中间行曾出现圆角灰块）。胶囊按钮的行内高亮不走这里。
struct PressableRowSurface<Label: View>: View {
    let isPressed: Bool
    @ViewBuilder let label: () -> Label
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        label()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isPressed {
                    Rectangle()
                        .fill(Token.shade.opacity(ShadeLevel.soft.opacity(in: colorScheme)))
                }
            }
            .containerShape(Rectangle())
            .contentShape(Rectangle())
    }
}
