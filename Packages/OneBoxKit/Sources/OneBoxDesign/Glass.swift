import SwiftUI

/// 液态玻璃的统一封装。规则（`docs/ios.md` 的「液态玻璃与 Token」一节）：系统自带的栏、弹层不手动叠玻璃；
/// Toast、悬浮面板与悬浮钮用这里的 `glassPanel` / `glassCapsule` / `.floating`；操作按钮走 `OneBoxButton` 的 `.glassProminent` / `.glass`；
/// 卡片、列表行、表单、图表是不透明的 `surface`；不要玻璃套玻璃；
/// 「降低透明度」与「增强对比度」由系统自动降级，不用自定义 `Material` 去覆盖。
extension View {
    /// glassPanel 把内容放在一块圆角玻璃上，用于浮在页面之上的面板。玻璃上的文字用 `ink`。
    public func glassPanel(cornerRadius: CGFloat = Radius.card) -> some View {
        glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }

    /// glassCapsule 把内容放在一块胶囊形的玻璃上，用于 Toast 这类窄而长的浮层。
    public func glassCapsule() -> some View {
        glassEffect(.regular, in: .capsule)
    }
}

/// GlassGroup 把相邻的几块玻璃放进同一个容器：靠近时系统会让它们融合，也才能用 `glassEffectID` 配合 `@Namespace` 做形变动画。
/// 玻璃不能互相采样，不放进同一个容器的相邻玻璃看起来会各自发灰。
public struct GlassGroup<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        GlassEffectContainer(spacing: spacing) { content }
    }
}

/// FloatingButtonStyle 是悬浮操作按钮的样式：圆形玻璃，点击范围不小于 44 pt，按下时有系统的玻璃反馈；图标随字号放大时圆也跟着变大。
public struct FloatingButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.ink)
            .padding(12)
            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
            // iOS 26 上玻璃按钮的可点与无障碍框只按图标算；要有内容形状才盖住整枚 44 点的圆钮。
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

extension ButtonStyle where Self == FloatingButtonStyle {
    /// floating 是悬浮操作按钮的样式。
    public static var floating: FloatingButtonStyle { FloatingButtonStyle() }
}
