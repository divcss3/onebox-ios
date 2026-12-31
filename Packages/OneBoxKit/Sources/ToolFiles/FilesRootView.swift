import OneBoxCore
import OneBoxDesign
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// FilesRootView 是「文件管理」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct FilesRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                FilesPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.files.root")
    }
}

/// FilesPage 是一列文件卡片；上传入口在导航栏右侧。
/// 列表始终是一个 `List`：滑动操作与下拉刷新才都能用，加载中、失败、空状态也都是列表里的一块，空着时同样能下拉。
/// `List` 用普通样式、自己画卡片（`groupedListRow`）：分组样式的圆角是系统定的，与别的页面的卡片对不上。
private struct FilesPage: View {
    let context: ToolContext
    @State private var model: FilesViewModel
    @State private var showsFileImporter = false
    @State private var photoItem: PhotosPickerItem?
    /// pendingDelete 是等着用户确认删除的那一项；确认框挂在页面上而不是行上，滑动操作收起时才不会把它打断。
    @State private var pendingDelete: FileItem?
    /// editingFile 是正开着的在线编辑弹层；每次打开都造一个新的模型，不带着上一次没保存的草稿。
    @State private var editingFile: FilesEditorModel?

    init(context: ToolContext) {
        self.context = context
        _model = State(initialValue: FilesViewModel(context: context))
    }

    var body: some View {
        fileList
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { uploadMenu }
            }
            .task { await model.load() }
            .refreshable { await model.load() }
            // 用 alert 而不是 confirmationDialog：后者在新系统上是个指向别处的气泡，还会省掉「取消」按钮。
            .alert(
                FilesMessages.deleteTitle,
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }),
                presenting: pendingDelete
            ) { file in
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    Task { await model.delete(file) }
                }
            } message: { file in
                Text(FilesMessages.deleteMessage(file.originalName))
            }
            .sheet(item: $editingFile) { editor in
                FilesEditorView(model: editor)
                    .sheetDetents()
            }
            .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.item]) { result in
                guard case .success(let url) = result else { return }
                importAndUpload(url)
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task { await exportAndUpload(item) }
            }
    }

    private var fileList: some View {
        List {
            // 公开链接意味着知道地址的人都能打开，这一条要常驻在眼前（加载中、失败、空着时也在），而不是藏在菜单里。
            Text(FilesMessages.uploadHint)
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listBlock()
            if model.uploading { uploadingCard }
            switch model.listState {
            case .loading:
                OneBoxCard { LoadingPlaceholder(rows: 4) }
                    .listBlock()
            case .failed(let message):
                InlineAlert(title: FilesMessages.loadFailureTitle, message: message) {
                    Task { await model.load() }
                }
                .listBlock()
            case .loaded(let state):
                loadedRows(state)
            }
        }
        .cardListStyle()
        .animated(value: model.files.map(\.id))
    }

    @ViewBuilder
    private func loadedRows(_ state: FilesListState) -> some View {
        if model.refreshFailed {
            StaleNote()
                .padding(.bottom, Spacing.lg)
                .listBlock()
        }
        if state.items.isEmpty {
            EmptyState(systemImage: "tray", title: FilesMessages.emptyList)
                .listBlock()
        }
        ForEach(Array(state.items.enumerated()), id: \.element.id) { index, file in
            FileRowView(
                file: file, server: context.server, isDeleting: model.deletingIDs.contains(file.id),
                showsEdit: FilesEditing.isEditable(file),
                onCopy: { model.copyLink(for: file) },
                onEdit: { editingFile = model.makeEditor(for: file) },
                onAskDelete: { pendingDelete = file }
            )
            .groupedListRow(
                GroupedListPosition(index: index, count: state.items.count, hasTrailingRow: state.hasMore),
                separatorInset: FileRowView.separatorInset)
        }
        if state.hasMore {
            loadMoreRow
                .groupedListRow(GroupedListPosition(isFirst: state.items.isEmpty, isLast: true))
        }
    }

    private var uploadingCard: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                uploadingTitle
                Spacer()
                cancelUploadButton
            }
            if let progress = model.uploadProgress {
                ProgressView(value: progress)
                    .accessibilityLabel("上传进度")
                    .accessibilityValue("\(Int((progress * 100).rounded()))%")
            } else {
                ProgressView()
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card))
        .padding(.bottom, Spacing.lg)
        .accessibilityIdentifier("files.uploading")
        .listBlock()
    }

    private var uploadingTitle: some View {
        Text(FilesMessages.uploading)
            .font(Typography.rowTitle)
            .foregroundStyle(.ink)
    }

    private var cancelUploadButton: some View {
        Button(FilesMessages.cancelUpload) { model.cancelUpload() }
            .font(Typography.rowTitle)
            .foregroundStyle(Token.link)
            .accessibilityIdentifier("files.cancelUpload")
    }

    private var loadMoreRow: some View {
        Button {
            Task { await model.loadMore() }
        } label: {
            HStack(spacing: Spacing.sm) {
                Spacer()
                if model.loadingMore { ProgressView() }
                Text(FilesMessages.loadMore)
                Spacer()
            }
            .font(Typography.rowTitle)
            .foregroundStyle(Token.link)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
        }
        .buttonStyle(.groupedRow)
        .disabled(model.loadingMore)
        .accessibilityIdentifier("files.loadMore")
    }

    /// uploadMenu 是导航栏右侧的「＋」：点开选「文件」或「照片与视频」。上传中禁用，和 Web 一致。
    private var uploadMenu: some View {
        PageMenu("上传", systemImage: "plus") {
            Button("文件") { showsFileImporter = true }
                .accessibilityIdentifier("files.pick.file")
            PhotosPicker(selection: $photoItem, matching: .any(of: [.images, .videos])) {
                Text("照片与视频")
            }
            .accessibilityIdentifier("files.pick.photos")
        }
        .disabled(model.uploading)
        .accessibilityIdentifier("files.upload")
    }

    // MARK: 选文件

    /// importAndUpload 把「文件」选出来的文件先拷到临时目录再上传：安全范围的访问只在这个函数里有效，
    /// 而上传要花很久，不能一直占着别的应用的文件。
    private func importAndUpload(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let copy = try TempFiles.copy(url, as: url.lastPathComponent)
            model.upload(fileURL: copy, filename: url.lastPathComponent, contentType: Self.mimeType(of: url))
        } catch {
            context.toasts.error(describeError(error))
        }
    }

    /// exportAndUpload 把相册里选的项落到临时文件再上传；不把动辄数百 MB 的视频读进内存。
    private func exportAndUpload(_ item: PhotosPickerItem) async {
        do {
            guard let picked = try await item.loadTransferable(type: PickedFile.self) else { return }
            model.upload(fileURL: picked.url, filename: picked.filename, contentType: Self.mimeType(of: picked.url))
        } catch {
            context.toasts.error(describeError(error))
        }
    }

    private static func mimeType(of url: URL) -> String {
        UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }
}

/// TempFiles 把文件放进临时目录；每份都在自己的子目录里，同名的文件不会互相覆盖。
enum TempFiles {
    static func copy(_ source: URL, as name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }
}

/// PickedFile 经 `FileRepresentation` 落到临时目录，不把整个文件读进内存。
private struct PickedFile: Transferable {
    let url: URL
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            let name = received.file.lastPathComponent
            return PickedFile(url: try TempFiles.copy(received.file, as: name), filename: name)
        }
    }
}
