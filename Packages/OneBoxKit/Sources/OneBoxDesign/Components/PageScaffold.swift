import SwiftUI

/// PageScaffold 是应用页的骨架：`canvas` 底色的纵向滚动页，内容按 `Spacing.xl` 分块、左右留 `Spacing.lg`，
/// 拖动时收起键盘。标题与操作按钮在系统导航栏里（`.navigationTitle` 与 `.toolbar`），页面里不再自己画标题；
/// 下拉刷新由调用方在外面加 `.refreshable`。底部的留白让最后一块能滚到标签栏与键盘之上。
public struct PageScaffold<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = Spacing.xl, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.canvas)
    }
}

extension View {
    /// sheetDetents 给底部弹层定停靠高度并显示拖动条：默认只有大号，需要半屏的弹层传 `[.medium, .large]`。
    /// 圆角、背景与手势都用系统的，不自己改。
    public func sheetDetents(_ detents: Set<PresentationDetent> = [.large]) -> some View {
        presentationDetents(detents).presentationDragIndicator(.visible)
    }
}
