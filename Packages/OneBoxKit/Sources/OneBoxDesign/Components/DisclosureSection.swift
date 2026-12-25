import SwiftUI

/// DisclosureMessages 是折叠行的旁白：手机上靠旁白知道这一行现在是展开还是收起。
/// iOS 独有：Web 的折叠按钮用 `aria-expanded` 说明，没有可见的文字。
public enum DisclosureMessages {
    public static let expanded = "已展开"
    public static let collapsed = "已折叠"
}

/// DisclosureSection 是一块默认收起的内容：一行标题（右边一个箭头），点一下展开或收起。
/// 不用系统的 `DisclosureGroup`：它的点击范围与旁白说法不由我们定，界面测试也没有稳定的抓手；这里整行都是一个按钮，
/// 旁白读出「已展开 / 已折叠」，箭头只是装饰。内容在收起时不进视图树，所以收起的内容不会被读到。
/// 标题的闭包拿到「现在是不是展开的」：收起时标题可以多带一句概要，展开后概要就在内容里，不必重复。
/// 调用方要从外面展开它（比如表单校验出错、错误写在折叠的内容里）时，传 `isExpanded` 绑定；不传就自己管。
/// 标题放在分组容器外面时（`GroupedHeader`），`headerInset` 补上与分组里文字对齐的左右缩进；展开与收起各给一下选择触觉。
public struct DisclosureSection<Label: View, Content: View>: View {
    private let identifier: String
    private let external: Binding<Bool>?
    private let headerInset: CGFloat
    private let label: (Bool) -> Label
    private let content: Content

    @State private var ownExpansion = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        identifier: String, isExpanded: Binding<Bool>? = nil, headerInset: CGFloat = 0,
        @ViewBuilder label: @escaping (Bool) -> Label, @ViewBuilder content: () -> Content
    ) {
        self.identifier = identifier
        external = isExpanded
        self.headerInset = headerInset
        self.label = label
        self.content = content()
    }

    private var isExpanded: Bool { external?.wrappedValue ?? ownExpansion }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Button {
                withAnimation(reduceMotion ? nil : Motion.snappy) {
                    if let external {
                        external.wrappedValue.toggle()
                    } else {
                        ownExpansion.toggle()
                    }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    label(isExpanded)
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "chevron.right")
                        .font(Typography.note.weight(.medium))
                        .foregroundStyle(.inkMuted)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, headerInset)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? DisclosureMessages.expanded : DisclosureMessages.collapsed)
            .accessibilityIdentifier("\(identifier).toggle")
            // 内容区单独裁剪：展开只做渐隐，不用从上方滑入，免得高内容（如图表）画出卡片与导航栏。
            // 先向内缩进、裁剪、再用负的缩进还回去：内容的布局尺寸不变，裁剪框四周各宽出一圈。
            // iOS 26 的开关、滑块拇指与玻璃按钮按下时会放大并带着阴影伸出自己的布局框，裁剪框紧贴内容就会切掉一截：
            // 最底下的按钮按住时底边被削平就是这样。宽出的量不超过卡片的内边距与上方的间距，画出去的部分仍在卡片里面。
            Group {
                if isExpanded {
                    content
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .clipped()
            .padding(.vertical, -Spacing.md)
            .padding(.horizontal, -Spacing.lg)
        }
        .haptic(.selection, trigger: isExpanded)
    }
}
