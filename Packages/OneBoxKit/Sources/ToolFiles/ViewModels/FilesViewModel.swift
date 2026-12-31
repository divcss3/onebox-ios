import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// FilesListState 是已经读到的那部分列表：新的在前；`hasMore` 说明服务器上是否还有更旧的。
public struct FilesListState: Sendable, Equatable {
    public var items: [FileItem]
    public var hasMore: Bool

    public init(items: [FileItem] = [], hasMore: Bool = false) {
        self.items = items
        self.hasMore = hasMore
    }
}

/// FilesViewModel 管列表的四种状态、翻页、上传与删除，行为逐条对齐 Web 的 `FilesView.vue` 与 `FileRow.vue`。
@MainActor @Observable
public final class FilesViewModel {
    public private(set) var listState: LoadState<FilesListState> = .loading
    /// refreshFailed 为真说明这一轮刷新失败了、列表是上一次读到的旧内容（第一次就失败走 `listState` 的失败态）。
    public private(set) var refreshFailed = false
    public private(set) var loadingMore = false
    /// deletingIDs 是正在删除的文件，界面据此把那一行置灰。
    public private(set) var deletingIDs: Set<Int> = []
    public private(set) var uploading = false
    /// uploadProgress 是 0…1；传输层还没报告进度时是 nil，界面显示不定长的转圈。
    public private(set) var uploadProgress: Double?

    private let context: ToolContext
    private let api: any FilesAPI
    private let pasteboard: any PasteboardWriting
    /// generation 在每次整页重读时加一：翻页或读取回来时发现它变了，说明列表已被换掉，这份结果作废。
    private var generation = 0
    private var uploadTask: Task<Void, Never>?
    /// uploadGeneration 标识当前这一次上传；取消之后才到的进度与收尾不能再改界面，也不能碰后来开始的上传。
    private var uploadGeneration = 0

    public init(
        context: ToolContext, api: (any FilesAPI)? = nil, pasteboard: any PasteboardWriting = SystemPasteboard()
    ) {
        self.context = context
        self.api = api ?? LiveFilesAPI(client: context.api)
        self.pasteboard = pasteboard
    }

    public var files: [FileItem] { listState.value?.items ?? [] }
    public var hasMore: Bool { listState.value?.hasMore ?? false }

    /// load 读第一页：首次进入、点「重试」、下拉刷新、删光后重取都走它。
    /// 已有数据时留着旧数据在后台刷新；失败了旧数据照常显示，只多一行「暂时刷新不了」。
    /// 请求放进独立的任务里：下拉刷新松手时 SwiftUI 会取消它自己的任务，不能连带取消这次读取。
    public func load() async {
        generation += 1
        let mine = generation
        listState.restart()
        refreshFailed = false
        // 在途的翻页属于旧列表，它的收尾不会再动这个标志（见 `loadMore`），所以这里直接放开，新列表马上能翻页。
        loadingMore = false
        await Task { await self.fetchFirstPage(generation: mine) }.value
    }

    private func fetchFirstPage(generation mine: Int) async {
        let result: Result<FilesListState, any Error>
        do {
            let page = try await api.list(before: nil)
            result = .success(FilesListState(items: page.items, hasMore: page.hasMore))
        } catch is CancellationError {
            return
        } catch {
            result = .failure(error)
        }
        guard mine == generation else { return }
        refreshFailed = listState.finish(result)
    }

    /// loadMore 追加下一页：以最后一项的 `id` 作 `before`。失败只弹提示，已有内容与「加载更多」都留着，可以再点。
    /// 结果基于**此刻**的列表追加，而不是请求发出时的那份：等待期间上传或删除过文件也没关系。
    public func loadMore() async {
        guard !loadingMore, hasMore, let last = files.last else { return }
        loadingMore = true
        let mine = generation
        defer { if mine == generation { loadingMore = false } }
        let page = await context.perform { try await self.api.list(before: last.id) }
        guard let page, mine == generation, var state = listState.value else { return }
        state.items += page.items
        state.hasMore = page.hasMore
        listState = .loaded(state)
    }

    /// upload 上传磁盘上的一个文件。超过上限在本地拦下、不发请求；成功后插到列表最前并提示；
    /// 失败由 `perform` 弹出服务器的原话，列表保持原样。
    public func upload(fileURL: URL, filename: String, contentType: String) {
        guard !uploading else { return }
        let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Timeouts.maxUploadBytes else {
            context.toasts.error(FilesMessages.uploadTooLarge)
            return
        }
        uploading = true
        uploadProgress = nil
        uploadGeneration += 1
        let mine = uploadGeneration
        uploadTask = Task {
            let created = await context.perform {
                try await self.api.upload(fileURL: fileURL, filename: filename, contentType: contentType) { fraction in
                    Task { @MainActor in self.reportProgress(fraction, upload: mine) }
                }
            }
            if mine == uploadGeneration { finishUpload() }
            guard let created else { return }
            insertAtFront(created)
            context.toasts.success(FilesMessages.uploaded)
        }
    }

    /// cancelUpload 放弃正在传的文件：请求被取消，不弹提示，列表不动。
    public func cancelUpload() {
        uploadGeneration += 1
        uploadTask?.cancel()
        finishUpload()
    }

    /// delete 删一项：成功后从列表拿掉并提示。已加载的删光、服务器上却还有时，不能显示「还没有文件」，要从头重取。
    /// 同一项在删除途中再要删，直接忽略（返回 false），不会连发两个请求、再弹一个「文件不存在」。
    @discardableResult
    public func delete(_ file: FileItem) async -> Bool {
        guard !deletingIDs.contains(file.id) else { return false }
        deletingIDs.insert(file.id)
        defer { deletingIDs.remove(file.id) }
        guard await context.perform({ try await self.api.remove(name: file.name) }) != nil else { return false }
        context.toasts.success(FilesMessages.deleted)
        guard var state = listState.value else { return true }
        state.items.removeAll { $0.id == file.id }
        if state.items.isEmpty && state.hasMore {
            listState = .loading
            await load()
        } else {
            listState = .loaded(state)
        }
        return true
    }

    /// copyLink 把公开链接放进剪贴板并提示；系统不让写（写进去又读不回来）时也要说一声。
    public func copyLink(for file: FileItem) {
        guard let url = PublicFileURL.make(server: context.server.address, name: file.name) else { return }
        if Clipboard.copy(url.absoluteString, pasteboard: pasteboard) {
            context.toasts.success(FilesMessages.linkCopied)
        } else {
            context.toasts.error(FilesMessages.copyFailed)
        }
    }

    /// makeEditor 为一项文本文件造出编辑弹层的模型；保存成功后只替换这一项的大小等字段，名字和公开地址不变。
    public func makeEditor(for file: FileItem) -> FilesEditorModel {
        FilesEditorModel(file: file, api: api, context: context) { [weak self] updated in
            self?.replace(updated)
        }
    }

    private func replace(_ file: FileItem) {
        guard var state = listState.value, let index = state.items.firstIndex(where: { $0.id == file.id }) else {
            return
        }
        state.items[index] = file
        listState = .loaded(state)
    }

    private func reportProgress(_ fraction: Double, upload mine: Int) {
        guard uploading, mine == uploadGeneration else { return }
        uploadProgress = min(max(fraction, 0), 1)
    }

    private func finishUpload() {
        uploading = false
        uploadProgress = nil
        uploadTask = nil
    }

    /// insertAtFront 把新传的文件放到最前。列表还没读出来（首次读取中或失败）时不动它：
    /// 硬造一个只含这一项的列表会让人以为别的文件都没了，等重试读到的列表里自然就有它。
    private func insertAtFront(_ file: FileItem) {
        guard var state = listState.value else { return }
        state.items.insert(file, at: 0)
        listState = .loaded(state)
    }
}
