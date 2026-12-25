import OneBoxDesign
import SwiftUI

/// MarkdownView 把模型回的 Markdown 画成原生视图：解析在 `MarkdownParser`，这里只管排版。
/// 排版比例照 Web 的 `.markdown`（`main.css`）：块与块之间 12 点，列表项之间 4 点，标题只有三档字号。
struct MarkdownView: View {
    let source: String

    var body: some View {
        MarkdownBlocksView(blocks: MarkdownParser.parse(source), spacing: 12)
            .tint(Token.link)
    }
}

/// MarkdownBlocksView 竖着排一串块。引用与列表项里还有块，所以它与 `MarkdownBlockView` 互相调用。
struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            // 流式回复每来一段就整份重排；块没变就不重画，所以每块 `equatable()`。
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block).equatable()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MarkdownBlockView: View, Equatable {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .paragraph(let inlines):
            MarkdownParagraph(inlines: inlines)
        case .heading(let level, let inlines):
            Text(MarkdownText.attributed(inlines))
                .font(Self.headingFont(level))
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        case .code(let code):
            MarkdownCodeBlock(code: code)
        case .quote(let blocks):
            MarkdownQuote(blocks: blocks)
        case .list(let start, let items):
            MarkdownList(start: start, items: items)
        case .table(let table):
            MarkdownTableView(table: table)
        case .rule:
            Rectangle().fill(Token.line).frame(height: 1)
        }
    }

    /// 标题只有三档：一级和二级用两档标题 Token，三级往后与正文同大、靠半粗区分——Web 也是这样。
    private static func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: Typography.title
        case 2: Typography.cardTitle
        default: Typography.rowTitle.weight(.semibold)
        }
    }
}

private struct MarkdownParagraph: View {
    let inlines: [MarkdownInline]

    var body: some View {
        Text(MarkdownText.attributed(inlines))
            .font(Typography.rowTitle)
            .lineSpacing(4)
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// MarkdownCodeBlock 是围栏代码块：不折行，太宽就在块里横着滑。
private struct MarkdownCodeBlock: View {
    let code: String

    var body: some View {
        ScrollView(.horizontal) {
            Text(code)
                .font(Typography.note.monospaced())
                .foregroundStyle(.ink)
                .fixedSize(horizontal: true, vertical: true)
                .padding(12)
                .textSelection(.enabled)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(
            Token.shade.opacity(0.04),
            in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

private struct MarkdownQuote: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle().fill(Token.line).frame(width: 4)
            MarkdownBlocksView(blocks: blocks, spacing: 8)
                .foregroundStyle(.inkSoft)
        }
        // 竖条没有自己的高度，要靠这一句撑到与引用的文字等高。
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MarkdownList: View {
    let start: Int?
    let items: [[MarkdownBlock]]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(marker(at: index))
                        .font(Typography.rowTitle)
                        .monospacedDigit()
                        .foregroundStyle(.inkSoft)
                        .frame(minWidth: 20, alignment: .trailing)
                    MarkdownBlocksView(blocks: item, spacing: 4)
                }
            }
        }
        .padding(.leading, 4)
    }

    private func marker(at index: Int) -> String {
        guard let start else { return "•" }
        return "\(start + index)."
    }
}

/// MarkdownTableView 是表格：列宽取各格的内容、最宽 240 点，格子里的字折行；整张表太宽就横着滑。
private struct MarkdownTableView: View {
    let table: MarkdownTable

    private static let columnCap: CGFloat = 240

    var body: some View {
        if !table.alignments.isEmpty {
            ScrollView(.horizontal) {
                Grid(horizontalSpacing: 1, verticalSpacing: 1) {
                    GridRow {
                        ForEach(Array(table.header.enumerated()), id: \.offset) { column, cell in
                            self.cell(cell, column: column, isHeader: true)
                                .gridColumnAlignment(self.alignment(column))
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
                // 格子之间留 1 点缝，缝里透出这层底色，就是表格线。
                .padding(1)
                .background(Token.line)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        switch table.alignments[safe: column] ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func cell(_ inlines: [MarkdownInline], column: Int, isHeader: Bool) -> some View {
        let horizontal = alignment(column)
        let frameAlignment = Alignment(horizontal: horizontal, vertical: .center)
        return Text(MarkdownText.attributed(inlines))
            .font(Typography.rowTitle)
            .fontWeight(isHeader ? .medium : .regular)
            .foregroundStyle(.ink)
            .multilineTextAlignment(textAlignment(column))
            .frame(maxWidth: Self.columnCap, alignment: frameAlignment)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            .background {
                ZStack {
                    Token.surface
                    if isHeader { Token.shade.opacity(0.04) }
                }
            }
    }

    private func textAlignment(_ column: Int) -> TextAlignment {
        switch table.alignments[safe: column] ?? .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

extension Array {
    /// 越界时给 nil，而不是崩溃：表格里某一行的格子数可以比表头少。
    fileprivate subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
