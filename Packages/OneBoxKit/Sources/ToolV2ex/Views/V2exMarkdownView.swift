import OneBoxDesign
import SwiftUI

/// V2exInlineSegment 是排好的一段行内内容：一段带样式的文字、一张经代理加载的 V2EX 图片，或一张直连的外链图片。
enum V2exInlineSegment: Equatable {
    case text(AttributedString)
    case proxiedImage(URL, alt: String)
    case directImage(URL, alt: String)
}

/// V2exMarkdownText 把行内元素排成 `AttributedString`；链接只认安全协议，图片交给调用方按代理规则另画。
enum V2exMarkdownText {
    struct Style {
        var strong = false
        var emphasis = false
        var strikethrough = false
        var code = false
        var link: URL?
    }

    static func segments(_ inlines: [V2exMarkdownInline], font: Font, color: Color, flattenImages: Bool)
        -> [V2exInlineSegment]
    {
        var result: [V2exInlineSegment] = []
        append(
            inlines, style: Style(), font: font, color: color, flattenImages: flattenImages, to: &result)
        return result
    }

    static func attributed(
        _ inlines: [V2exMarkdownInline], font: Font, color: Color, flattenImages: Bool = true
    ) -> AttributedString {
        var result = AttributedString()
        for segment in segments(inlines, font: font, color: color, flattenImages: flattenImages) {
            if case .text(let text) = segment { result.append(text) }
        }
        return result
    }

    private static func append(
        _ inlines: [V2exMarkdownInline], style: Style, font: Font, color: Color, flattenImages: Bool,
        to result: inout [V2exInlineSegment]
    ) {
        for inline in inlines {
            switch inline {
            case .text(let text):
                appendRun(text, style: style, font: font, color: color, to: &result)
            case .strong(let inner):
                var nested = style
                nested.strong = true
                append(inner, style: nested, font: font, color: color, flattenImages: flattenImages, to: &result)
            case .emphasis(let inner):
                var nested = style
                nested.emphasis = true
                append(inner, style: nested, font: font, color: color, flattenImages: flattenImages, to: &result)
            case .strikethrough(let inner):
                var nested = style
                nested.strikethrough = true
                append(inner, style: nested, font: font, color: color, flattenImages: flattenImages, to: &result)
            case .code(let code):
                var nested = style
                nested.code = true
                appendRun(code, style: nested, font: font, color: color, to: &result)
            case .link(let inner, let href):
                var nested = style
                nested.link = URL(string: href)
                append(inner, style: nested, font: font, color: color, flattenImages: flattenImages, to: &result)
            case .lineBreak:
                appendRun("\n", style: style, font: font, color: color, to: &result)
            case .image(let rawURL, let alt):
                let fallback = alt.isEmpty ? V2exMessages.imageFallback : alt
                if !flattenImages, let url = V2exImageURL.proxiableURL(rawURL) {
                    result.append(.proxiedImage(url, alt: fallback))
                } else if !flattenImages, let url = V2exImageURL.directURL(rawURL) {
                    result.append(.directImage(url, alt: fallback))
                } else if let href = V2exImageURL.safeLink(rawURL) {
                    var nested = style
                    nested.link = href
                    appendRun(fallback, style: nested, font: font, color: color, to: &result)
                } else {
                    appendRun(fallback, style: style, font: font, color: color, to: &result)
                }
            }
        }
    }

    /// linkAttributed 给外链图片失败后的回退链接用与 Markdown 链接一样的蓝色下划线样式。
    static func linkAttributed(_ text: String, href: URL, font: Font) -> AttributedString {
        var run = AttributedString(text)
        run.font = font
        run.foregroundColor = Token.link
        run.link = href
        run.underlineStyle = .single
        return run
    }

    private static func appendRun(
        _ text: String, style: Style, font: Font, color: Color, to result: inout [V2exInlineSegment]
    ) {
        guard !text.isEmpty else { return }
        var run = AttributedString(text)
        var resolvedFont = style.code ? font.monospaced() : font
        if style.strong { resolvedFont = resolvedFont.weight(.semibold) }
        if style.emphasis { resolvedFont = resolvedFont.italic() }
        run.font = resolvedFont
        run.foregroundColor = style.link == nil ? color : Token.link
        if style.code { run.backgroundColor = Token.shade.opacity(0.06) }
        if style.strikethrough { run.strikethroughStyle = .single }
        if let link = style.link {
            run.link = link
            run.underlineStyle = .single
        }
        if case .text(var existing)? = result.last {
            existing.append(run)
            result[result.count - 1] = .text(existing)
        } else {
            result.append(.text(run))
        }
    }
}

/// V2exMarkdownView 画一段 V2EX 的 Markdown（主题正文或回复内容）。
struct V2exMarkdownView: View {
    private let blocks: [V2exMarkdownBlock]

    init(_ source: String) {
        blocks = V2exMarkdownParser.parse(source)
    }

    var body: some View {
        V2exMarkdownBlocksView(blocks: blocks, spacing: Spacing.md)
            .tint(Token.link)
    }
}

private struct V2exMarkdownBlocksView: View {
    let blocks: [V2exMarkdownBlock]
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                V2exMarkdownBlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct V2exMarkdownBlockView: View {
    let block: V2exMarkdownBlock

    var body: some View {
        switch block {
        case .paragraph(let inlines):
            V2exMarkdownInlinesView(
                segments: V2exMarkdownText.segments(
                    inlines, font: Typography.rowTitle, color: Token.ink, flattenImages: false))
        case .heading(let level, let inlines):
            let attributed = V2exMarkdownText.attributed(
                inlines, font: Self.headingFont(level), color: Token.ink, flattenImages: true)
            Text(attributed)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
        case .code(let code):
            V2exMarkdownCodeBlock(code: code)
        case .quote(let blocks):
            HStack(alignment: .top, spacing: Spacing.md) {
                Rectangle()
                    .fill(Token.line)
                    .frame(width: 3)
                V2exMarkdownBlocksView(blocks: blocks, spacing: Spacing.sm)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .list(let ordered, let start, let items):
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, itemBlocks in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(verbatim: marker(ordered: ordered, start: start, index: index))
                            .font(Typography.rowTitle)
                            .monospacedDigit()
                            .foregroundStyle(.inkSoft)
                            .frame(minWidth: 20, alignment: .trailing)
                        V2exMarkdownBlocksView(blocks: itemBlocks, spacing: Spacing.xs)
                    }
                }
            }
            .padding(.leading, Spacing.xs)
        case .table(let table):
            V2exMarkdownTableView(table: table)
        case .rule:
            Rectangle()
                .fill(Token.line)
                .frame(height: 1)
        }
    }

    private static func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: Typography.title
        case 2: Typography.cardTitle
        default: Typography.rowTitle.weight(.semibold)
        }
    }

    private func marker(ordered: Bool, start: Int, index: Int) -> String {
        ordered ? "\(start + index)." : "•"
    }
}

private struct V2exMarkdownInlinesView: View {
    let segments: [V2exInlineSegment]

    @Environment(\.v2exExternalImageOverrides) private var overrides

    var body: some View {
        if segments.count == 1, case .text(let attributed) = segments[0] {
            V2exMarkdownAttributedText(attributed: attributed)
        } else {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .text(let attributed):
                        V2exMarkdownAttributedText(attributed: attributed)
                    case .proxiedImage(let url, let alt):
                        V2exProxiedImageView(url: url, alt: alt)
                    case .directImage(let url, let alt):
                        V2exExternalImageView(
                            url: url, alt: alt, loader: overrides.loader ?? V2exExternalImageLoader.shared)
                    }
                }
            }
        }
    }
}

private struct V2exMarkdownAttributedText: View {
    let attributed: AttributedString

    var body: some View {
        Text(attributed)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

private struct V2exMarkdownCodeBlock: View {
    let code: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(Typography.note.monospaced())
                .foregroundStyle(.ink)
                .fixedSize(horizontal: true, vertical: true)
                .padding(Spacing.md)
                .textSelection(.enabled)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(Token.shade.opacity(0.04), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

private struct V2exMarkdownTableView: View {
    let table: V2exMarkdownTable

    private static let columnCap: CGFloat = 200

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(horizontalSpacing: 1, verticalSpacing: 1) {
                GridRow {
                    ForEach(Array(table.header.enumerated()), id: \.offset) { column, cell in
                        self.cell(cell, column: column, isHeader: true)
                            .gridColumnAlignment(alignment(column))
                    }
                }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                            self.cell(cell, column: column, isHeader: false)
                        }
                    }
                }
            }
            .padding(1)
            .background(Token.line)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        switch table.alignments[safe: column] ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func textAlignment(_ column: Int) -> TextAlignment {
        switch table.alignments[safe: column] ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func cell(_ inlines: [V2exMarkdownInline], column: Int, isHeader: Bool) -> some View {
        let horizontal = alignment(column)
        let frameAlignment = Alignment(horizontal: horizontal, vertical: .center)
        let attributed = V2exMarkdownText.attributed(inlines, font: Typography.rowTitle, color: Token.ink)
        return Text(attributed)
            .multilineTextAlignment(textAlignment(column))
            .frame(maxWidth: Self.columnCap, alignment: frameAlignment)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            .background {
                ZStack {
                    Token.surface
                    if isHeader { Token.shade.opacity(0.04) }
                }
            }
    }
}

extension Array {
    fileprivate subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
