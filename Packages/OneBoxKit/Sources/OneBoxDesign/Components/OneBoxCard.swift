import SwiftUI

extension EnvironmentValues {
    /// isInsideSurface 为真表示内容已经在 `OneBoxCard` 或 `GroupedSection` 的不透明底上，
    /// 就地的提示（`InlineAlert`）据此不再自己画一层底。
    @Entry var isInsideSurface: Bool = false
}

/// OneBoxCard 是内容的容器，对应 Web 的 `AppleCard` 的用途：不透明的 `surface` 底、`radius-card` 圆角，是平的，
/// 没有描边也没有阴影（卡片靠与 `canvas` 的明度差分出层次，和系统的分组列表一样）。
/// 卡片、列表行、表单、图表都是不透明的 `surface`；操作按钮用 `OneBoxButton` 的玻璃样式，不要在这类容器上再叠一层玻璃面板。
/// 一行行的列表用 `GroupedSection`，它带行间的发丝线；`padded` 关掉时由内容自己管边距。
public struct OneBoxCard<Content: View>: View {
    private let padded: Bool
    private let content: Content

    public init(padded: Bool = true, @ViewBuilder content: () -> Content) {
        self.padded = padded
        self.content = content()
    }

    public var body: some View {
        content
            .environment(\.isInsideSurface, true)
            .padding(padded ? Spacing.lg : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: .rect(cornerRadius: Radius.card))
    }
}

/// SectionHeader 是卡片或一节内容的小标题：`headline` 字号，副标题在下，右侧可放这一节的操作。
/// 页面的标题在导航栏里，不用它；分组外的小标题用 `GroupedSection` 的 `header`。
public struct SectionHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let trailing: Trailing

    public init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
            }
            Spacer(minLength: Spacing.sm)
            trailing
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    public init(_ title: String, subtitle: String? = nil) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

/// EmptyHint 是「没有内容」时的一句话，对应 Web 里的 `text-sm text-ink-soft`：说明为什么空、下一步做什么，不做插画。
/// 整页或整块都空时用带图标的 `EmptyState`。
public struct EmptyHint: View {
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// InlineAlert 是就地显示的失败提示，对应 Web 页面里加载失败的那一块：淡红底、红色的警示图标，标题加原因，带一个「重试」。
/// 读失败写在界面里就用它，不弹 Toast（写失败才弹）。
/// 放在 `OneBoxCard` 或 `GroupedSection` 里时不再画淡红底与边距：容器本身就是一块底，再画一块是卡片套卡片；边距由容器或调用方给。
public struct InlineAlert: View {
    /// retryLabel 是重试按钮上的字，与 Web 一致。
    static let retryLabel = "重试"

    private let title: String?
    private let message: String
    private let retry: (@MainActor () -> Void)?
    @Environment(\.isInsideSurface) private var isInsideSurface

    public init(title: String? = nil, message: String, retry: (@MainActor () -> Void)? = nil) {
        self.title = title
        self.message = message
        self.retry = retry
    }

    public var body: some View {
        // 字号放大后横着放不下，改成竖着排：按钮在文字下面，仍然整行可点。
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Spacing.md) {
                icon
                texts
                Spacer(minLength: Spacing.sm)
                retryButton
            }
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .top, spacing: Spacing.md) {
                    icon
                    texts
                }
                retryButton
            }
        }
        .padding(isInsideSurface ? 0 : Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Token.danger.opacity(isInsideSurface ? 0 : 0.1), in: .rect(cornerRadius: Radius.card))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inlineAlert")
    }

    private var icon: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(Typography.icon)
            .foregroundStyle(.danger)
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let title {
                Text(title)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
            }
            Text(message)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
    }

    @ViewBuilder private var retryButton: some View {
        if let retry {
            OneBoxButton(Self.retryLabel, variant: .secondary, size: .small, action: retry)
                .accessibilityIdentifier("inlineAlert.retry")
        }
    }
}
