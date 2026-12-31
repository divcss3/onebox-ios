import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FileRowView 是列表里的一个文件：类型图标块、原名、公开名（等宽）、大小与上传时间；点一下在浏览器里打开，
/// 左划删除，右划复制链接，纯文本还能在线编辑，长按有完整菜单。删除要先确认，确认框由页面统一弹（`onAskDelete`）。
/// 行的底、圆角与分隔线由页面按它在卡片里的位置画（`groupedListRow`），这里只管内容与左右的内边距。
struct FileRowView: View {
    let file: FileItem
    let server: ServerInfo
    let isDeleting: Bool
    let showsEdit: Bool
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onAskDelete: () -> Void

    @Environment(\.openURL) private var openURL

    /// tileSize 是图标块的边长；固定值：块里只放一个符号，随字号放大只会把图标撑成一大块。
    private static let tileSize: CGFloat = 40

    /// separatorInset 让行间的分隔线从文字的左边起：图标块在左边，要让开它。
    static let separatorInset = Spacing.lg + tileSize + Spacing.md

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
            if showsEdit {
                Button(action: onEdit) {
                    Text(FilesMessages.edit)
                }
                .tint(Token.accent)
                .accessibilityIdentifier("files.edit.\(file.id)")
            }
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
            if showsEdit {
                Button(action: onEdit) {
                    Label(FilesMessages.edit, systemImage: "pencil")
                }
            }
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
        HStack(alignment: .top, spacing: Spacing.md) {
            icon
            texts
            Spacer(minLength: 0)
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
            .font(Typography.icon)
            .foregroundStyle(Token.accent)
            .frame(width: Self.tileSize, height: Self.tileSize)
            .background(Token.accent.opacity(0.12), in: .rect(cornerRadius: Radius.thumb))
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(file.originalName)
                .font(Typography.rowTitle.weight(.medium))
                .lineLimit(1)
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
