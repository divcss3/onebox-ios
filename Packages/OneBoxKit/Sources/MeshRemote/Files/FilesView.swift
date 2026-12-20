import SwiftUI
import UIKit

struct FilesView: View {
    let connection: MeshServerConnection
    let node: MeshNode

    @State private var session: FilesSession?
    /// Bumped to ask the task below for a fresh session after a disconnect.
    @State private var attempt = 0
    @State private var showNewFolderPrompt = false
    @State private var newFolderName = ""
    @State private var renameTarget: FileEntry?
    @State private var renameText = ""
    @State private var deleteTarget: FileEntry?
    @State private var showImporter = false
    @State private var shareURL: URL?
    @State private var transferError: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let session {
                content(session)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(session?.displayPath ?? node.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .task(id: attempt) {
            guard session == nil else { return }
            let newSession = FilesSession(connection: connection, node: node)
            session = newSession
            await newSession.start()
        }
        .onDisappear { session?.stop() }
        .alert("新建文件夹", isPresented: $showNewFolderPrompt) {
            TextField("文件夹名称", text: $newFolderName)
            Button("创建") {
                let name = newFolderName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                Task { await session?.makeDirectory(named: name) }
                newFolderName = ""
            }
            Button("取消", role: .cancel) { newFolderName = "" }
        }
        .alert("重命名", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("名称", text: $renameText)
            Button("重命名") {
                if let target = renameTarget, !renameText.isEmpty {
                    Task { await session?.rename(target, to: renameText) }
                }
                renameTarget = nil
            }
            Button("取消", role: .cancel) { renameTarget = nil }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item]) { result in
            guard case .success(let url) = result, let session else { return }
            Task {
                do { try await session.upload(fileURL: url) }
                catch { transferError = error.localizedDescription }
            }
        }
        .sheet(item: Binding(
            get: { shareURL.map(ShareItem.init) },
            set: { if $0 == nil { shareURL = nil } }
        )) { item in
            ShareSheet(url: item.url)
        }
        .alert("传输失败", isPresented: Binding(
            get: { transferError != nil },
            set: { if !$0 { transferError = nil } }
        )) {
            Button("确定") { transferError = nil }
        } message: {
            Text(transferError ?? "")
        }
    }

    @ViewBuilder
    private func content(_ session: FilesSession) -> some View {
        ZStack {
            switch session.state {
            case .connecting:
                ProgressView("正在连接 \(node.name)…")
            case .closed(let message):
                SessionEndedOverlay(message: message,
                                    onReconnect: {
                                        session.stop()          // the shadowed parameter
                                        self.session = nil      // the @State the task watches
                                        self.attempt += 1
                                    },
                                    onDismiss: { dismiss() })
            case .ready:
                listView(session)
            }

            if let transfer = session.transfer {
                TransferOverlay(progress: transfer) {
                    session.cancelTransfer()
                }
            }
        }
    }

    @ViewBuilder
    private func listView(_ session: FilesSession) -> some View {
        List {
            if !session.pathComponents.isEmpty {
                Button {
                    Task { await session.goUp() }
                } label: {
                    Label("返回", systemImage: "arrow.turn.left.up")
                        .foregroundStyle(Color.accentColor)
                }
            }

            if let error = session.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }

            ForEach(session.entries) { entry in
                row(entry, session: session)
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if session.isLoading {
                ProgressView()
            } else if session.entries.isEmpty && session.lastError == nil {
                ContentUnavailableView("空文件夹", systemImage: "folder")
            }
        }
        .refreshable {
            await session.list()
        }
    }

    @ViewBuilder
    private func row(_ entry: FileEntry, session: FilesSession) -> some View {
        Button {
            if entry.kind == .file {
                Task {
                    do { shareURL = try await session.download(entry) }
                    catch is CancellationError { }
                    catch { transferError = error.localizedDescription }
                }
            } else {
                Task { await session.enter(entry) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon(for: entry))
                    .font(.title3)
                    .foregroundStyle(entry.kind == .file ? Color.secondary : Color.accentColor)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .lineLimit(1)
                        .foregroundStyle(Color.primary)
                    HStack(spacing: 6) {
                        if entry.kind == .file {
                            Text(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file))
                        } else if entry.kind == .drive, let free = entry.freeBytes {
                            Text("\(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) 可用")
                        }
                        if let date = entry.modified {
                            Text(date, style: .date)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                }

                Spacer()

                if entry.kind != .file {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            if entry.kind != .drive {
                // Deliberately NOT role: .destructive — that makes the List
                // pre-animate the row's removal before we've confirmed,
                // causing a visible flicker when the row snaps back.
                Button("删除", systemImage: "trash") {
                    deleteTarget = entry
                }
                .tint(.red)
                Button("重命名", systemImage: "pencil") {
                    renameTarget = entry
                    renameText = entry.name
                }
                .tint(.orange)
            }
        }
        .popover(isPresented: Binding(
            get: { deleteTarget == entry },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            VStack(spacing: 16) {
                Text("删除 \(entry.name)？")
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.center)
                Button("删除", role: .destructive) {
                    deleteTarget = nil
                    Task { await session.delete(entry, recursive: entry.kind == .directory) }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                Button("取消") { deleteTarget = nil }
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .frame(minWidth: 240)
            .presentationCompactAdaptation(.popover)
        }
    }

    private func icon(for entry: FileEntry) -> String {
        switch entry.kind {
        case .drive:
            return entry.driveType == "REMOVABLE" ? "externaldrive" : "internaldrive"
        case .directory:
            return "folder.fill"
        case .file:
            let ext = (entry.name as NSString).pathExtension.lowercased()
            switch ext {
            case "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp": return "photo"
            case "mp4", "mov", "avi", "mkv": return "film"
            case "mp3", "wav", "flac", "m4a": return "music.note"
            case "pdf": return "doc.richtext"
            case "zip", "7z", "tar", "gz", "rar": return "doc.zipper"
            case "txt", "log", "md", "json", "xml", "conf", "ini": return "doc.text"
            case "exe", "msi", "app", "dmg", "pkg", "deb", "rpm": return "shippingbox"
            default: return "doc"
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Button("上传文件", systemImage: "square.and.arrow.up") {
                    showImporter = true
                }
                Button("新建文件夹", systemImage: "folder.badge.plus") {
                    showNewFolderPrompt = true
                }
                Button("刷新", systemImage: "arrow.clockwise") {
                    Task { await session?.list() }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}

struct TransferOverlay: View {
    let progress: FileTransferProgress
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: progress.isUpload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(Color.accentColor)
            Text(progress.fileName)
                .font(.callout.weight(.medium))
                .lineLimit(1)
            ProgressView(value: progress.fraction)
                .frame(width: 200)
            Text("\(ByteCountFormatter.string(fromByteCount: progress.transferred, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: progress.total, countStyle: .file))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("取消", role: .cancel, action: onCancel)
                .buttonStyle(.bordered)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .shadow(radius: 20)
    }
}
