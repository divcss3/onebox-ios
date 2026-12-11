import OneBoxDesign
import SwiftUI

/// BinanceBannerView 是页面顶部的一条横幅：淡红底加警示图标，标题、说明，可再带一句补充和一个按钮。
/// 样子与 `InlineAlert` 一致；这里自己写是因为币安页上同时可能有好几条（云服务的问题、连接、读取失败、操作结果不确定），
/// 每条要有自己的标识，`InlineAlert` 的标识是固定的。
/// 字号放大后图标与标题排一行、说明与按钮占满整行宽：图标独占一列的话，说明被挤成窄窄的一条，折很多行。
struct BinanceBannerView: View {
    struct Action {
        let title: String
        let identifier: String
        let perform: @MainActor () -> Void
    }

    let identifier: String
    let title: String
    let message: String
    var note: String?
    var action: Action?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    HStack(alignment: .top, spacing: Spacing.md) {
                        icon
                        titleText
                    }
                    details
                    actionButton
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.md) {
                    icon
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            titleText
                            details
                        }
                        actionButton
                    }
                }
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Token.danger.opacity(0.1), in: .rect(cornerRadius: Radius.card))
    }

    private var icon: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.title3)
            .foregroundStyle(.danger)
            .accessibilityHidden(true)
    }

    private var titleText: some View {
        Text(title)
            .font(.body.weight(.medium))
            .foregroundStyle(.ink)
            .accessibilityIdentifier("\(identifier).title")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(message)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("\(identifier).message")
            if let note {
                Text(note)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("\(identifier).note")
            }
        }
    }

    @ViewBuilder private var actionButton: some View {
        if let action {
            OneBoxButton(action.title, variant: .secondary, size: .small, action: action.perform)
                .accessibilityIdentifier(action.identifier)
        }
    }
}
