import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FileRowView 是列表里的一个文件：类型图标块、原名、公开名（等宽）、大小与上传时间；点一下在浏览器里打开，
/// 右划删除，左划复制链接，长按有完整菜单。删除要先确认，确认框由页面统一弹（`onAskDelete`）。
/// 行的底、圆角与分隔线由页面按它在卡片里的位置画（`groupedListRow`），这里只管内容与左右的内边距。
struct FileRowView: View {
    let file: FileItem
    let server: ServerInfo
    let isDeleting: Bool
    let onCopy: () -> Void
    let onAskDelete: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    /// tileSize 是图标块的边长；固定值：块里只放一个符号，随字号放大只会把图标撑成一大块。
    private static let tileSize: CGFloat = 40

    /// separatorInset 让行间的分隔线从文字的左边起：图标块在左边时要让开它，辅助功能字号下图标换到文字上面，就从内边距起。
    static func separatorInset(isAccessibilitySize: Bool) -> CGFloat {
        isAccessibilitySize ? Spacing.lg : Spacing.lg + tileSize + Spacing.md
    }

    private var viewURL: URL? { PublicFileURL.make(server: server.address, name: file.name) }
    private var downloadURL: URL? { PublicFileURL.make(server: server.address, name: file.name, download: true) }

    var body: some View {
        Button {
            if let viewURL { openURL(viewURL) }
        } label: {
            rowContent
        }
        .buttonStyle(.groupedRow)
        .accessibilityHint("在浏览器里打开")
        .accessibilityIdentifier("files.row.\(file.id)")
        // 滑动里的删除不用 `.destructive` 角色：那个角色会让系统当场播放「行被删掉」的动画，
        // 还没确认就把行收走，并且会把紧随其后的确认框一起打断。红色靠 `tint`。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(action: onAskDelete) {
                Text("删除")
            }
            .tint(Color.danger)
            .accessibilityIdentifier("files.delete.\(file.id)")
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(action: onCopy) {
                Text("复制链接")
            }
            .tint(Token.accent)
            .accessibilityIdentifier("files.copy.\(file.id)")
        }
        .contextMenu {
            if let viewURL {
                Link(destination: viewURL) { Label("查看", systemImage: "eye") }
            }
            if let downloadURL {
                ShareLink(item: downloadURL) { Label("分享 / 下载", systemImage: "square.and.arrow.up") }
            }
            Button(action: onCopy) {
                Label("复制链接", systemImage: "link")
            }
            Button(role: .destructive, action: onAskDelete) {
                Label("删除", systemImage: "trash")
            }
        }
        .disabled(isDeleting)
    }

    private var rowContent: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // 大字号下并排只剩窄窄一条文字，图标挪到文字上面，文字占满整行。
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    icon
                    texts
                }
            } else {
                HStack(alignment: .top, spacing: Spacing.md) {
                    icon
                    texts
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// icon 是类型图标块：符号只是辅助辨认，不靠颜色。
    private var icon: some View {
        Image(systemName: FileSymbol.name(for: file.contentType))
            .font(.title3)
            .foregroundStyle(Token.accent)
            .frame(width: Self.tileSize, height: Self.tileSize)
            .background(Token.accent.opacity(0.12), in: .rect(cornerRadius: Radius.thumb))
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(file.originalName)
                .font(Typography.rowTitle.weight(.medium))
                // 大字号下一行只放得下几个字，多给两行；平时一行、中间省略，扩展名还看得见。
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                .truncationMode(.middle)
                .multilineTextAlignment(.leading)
                .foregroundStyle(.ink)
            Text(file.name)
                .font(Typography.rowDetail.monospaced())
                .foregroundStyle(.inkSoft)
            Text("\(Format.bytes(Double(file.size))) · 上传于 \(Format.dateTime(file.createdAt))")
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .multilineTextAlignment(.leading)
        }
    }
}
