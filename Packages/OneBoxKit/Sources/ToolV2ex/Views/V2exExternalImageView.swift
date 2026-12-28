import OneBoxDesign
import SwiftUI

/// V2exImagePlaceholderView 是正文图片加载中的占位：淡底圆角块，沿用现有样式；知道图片宽高比时按比例占位，避免离屏回来时跳动。
struct V2exImagePlaceholderView: View {
    var aspectRatio: CGFloat? = nil

    var body: some View {
        Group {
            if let aspectRatio, aspectRatio > 0 {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Token.shade.opacity(0.05))
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay { ProgressView() }
            } else {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(Token.shade.opacity(0.05))
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .overlay { ProgressView() }
            }
        }
    }
}

/// V2exImageFailureView 是图片失败时的回退：代理图片仍写出 alt；外链图片写出可点的链接（alt 为空写「图片」）。
struct V2exImageFailureView: View {
    let fallback: String
    var link: URL? = nil

    private var icon: some View {
        Image(systemName: "photo")
            .font(Typography.icon)
            .foregroundStyle(.inkMuted)
            .accessibilityHidden(true)
    }

    var body: some View {
        if let link {
            HStack(spacing: Spacing.sm) {
                icon
                Text(V2exMarkdownText.linkAttributed(fallback, href: link, font: Typography.rowDetail))
                    .accessibilityIdentifier("v2ex.externalImage.link")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: Spacing.sm) {
                icon
                Text(fallback)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(V2exMessages.imageFailed)：\(fallback)")
        }
    }
}

/// V2exExternalImageView 画一张外链图片：只有滚动到可见区域才加载，离屏立即取消并释放；
/// 加载中显示占位，成功显示下采样后的图，失败或解不出时回退为可点的链接。
struct V2exExternalImageView: View {
    private let url: URL
    private let alt: String
    @State private var model: V2exExternalImageModel

    init(url: URL, alt: String, loader: V2exExternalImageLoader) {
        self.url = url
        self.alt = alt
        _model = State(initialValue: V2exExternalImageModel(url: url, loader: loader))
    }

    private var fallback: String {
        let trimmed = alt.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? V2exMessages.imageFallback : trimmed
    }

    var body: some View {
        Group {
            switch model.phase {
            case .idle, .loading:
                V2exImagePlaceholderView(aspectRatio: model.aspectRatio)
            case .loaded(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .accessibilityLabel(fallback)
                    .accessibilityIdentifier("v2ex.externalImage.loaded")
            case .failed:
                V2exImageFailureView(fallback: fallback, link: url)
            }
        }
        // threshold 不能写 0：系统按「可见比例 ≥ 阈值」判断，0 会让屏外的图片也被当成可见而预加载。
        .onScrollVisibilityChange(threshold: 0.01) { visible in
            model.setVisible(visible)
        }
        .onDisappear {
            model.setVisible(false)
        }
    }
}
