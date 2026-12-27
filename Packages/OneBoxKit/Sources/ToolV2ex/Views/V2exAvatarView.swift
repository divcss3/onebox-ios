import OneBoxDesign
import SwiftUI
import UIKit

/// V2exAvatarView 是 V2EX 的用户头像：只经 `/api/v2ex/image?url=` 带凭据取（不能交给 `AsyncImage`），
/// 不是允许的地址或加载失败时显示用户名首字母。
struct V2exAvatarView: View {
    enum Size {
        case small
        case medium

        var side: CGFloat {
            switch self {
            case .small: 32
            case .medium: 40
            }
        }

        var font: Font {
            switch self {
            case .small: Typography.caption.weight(.medium)
            case .medium: Typography.rowDetail.weight(.medium)
            }
        }
    }

    let src: String
    let name: String
    var size: Size = .small

    @Environment(\.toolContext) private var context
    @State private var image: UIImage?
    @State private var failed = false

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    private var query: URLQueryItem? {
        failed ? nil : V2exImageURL.query(for: src)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Token.shade.opacity(0.08))
            Text(verbatim: initial)
                .font(size.font)
                .foregroundStyle(.inkSoft)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.side, height: size.side)
                    .clipShape(Circle())
            }
        }
        .frame(width: size.side, height: size.side)
        .overlay {
            Circle()
                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
        .task(id: src) { await load() }
    }

    private func load() async {
        image = nil
        failed = false
        guard let context, let query else { return }
        if let loaded = await context.images.image(at: "/v2ex/image", query: [query], using: context.api) {
            guard !Task.isCancelled else { return }
            image = loaded
        } else if !Task.isCancelled {
            failed = true
        }
    }
}

/// V2exProxiedImageView 是 Markdown 正文里的图片：只加载经 `/api/v2ex/image` 允许的 V2EX 图床地址，
/// 用 `ToolContext` 的带凭据客户端取并缓存；失败时写出 alt 文字。
struct V2exProxiedImageView: View {
    private enum Phase {
        case loading
        case loaded(UIImage)
        case failed
    }

    let url: URL
    let alt: String

    @Environment(\.toolContext) private var context
    @State private var phase = Phase.loading

    private var fallback: String {
        alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? V2exMessages.imageFallback : alt
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Token.shade.opacity(0.05))
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .overlay { ProgressView() }
            case .loaded(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .accessibilityLabel(fallback)
            case .failed:
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "photo")
                        .font(Typography.icon)
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                    Text(fallback)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(V2exMessages.imageFailed)：\(fallback)")
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        guard let context else {
            phase = .failed
            return
        }
        phase = .loading
        let query = URLQueryItem(name: "url", value: url.absoluteString)
        if let image = await context.images.image(at: "/v2ex/image", query: [query], using: context.api) {
            guard !Task.isCancelled else { return }
            phase = .loaded(image)
        } else if !Task.isCancelled {
            phase = .failed
        }
    }
}
