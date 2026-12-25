import SwiftUI

/// EmptyState 是整页或整块没有内容时的样子：大图标、一句标题、一句说明，可选一个按钮把人带去下一步。
/// 卡片里「这一小段没有数据」仍用一行字的 `EmptyHint`，不要拿它顶替。
public struct EmptyState: View {
    private let systemImage: String
    private let title: String
    private let message: String?
    private let actionTitle: String?
    private let action: (@MainActor () -> Void)?

    public init(
        systemImage: String, title: String, message: String? = nil, actionTitle: String? = nil,
        action: (@MainActor () -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: systemImage)
                .font(Typography.largeIcon)
                .imageScale(.large)
                .foregroundStyle(.inkMuted)
                .accessibilityHidden(true)
            Text(title)
                .font(Typography.title)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                OneBoxButton(actionTitle, variant: .secondary, size: .small, action: action)
                    .accessibilityIdentifier("emptyState.action")
                    .padding(.top, Spacing.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
        .padding(.horizontal, Spacing.lg)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyState")
    }
}
