import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFiles

/// sampleFile 造一条明显是假数据的文件记录。
func sampleFile(_ id: Int) -> FileItem {
    FileItem(
        id: id, name: "a\(id).bin", originalName: "f\(id).bin", size: 10, contentType: "application/octet-stream",
        createdAt: "2026-12-01T00:00:00Z")
}

/// sampleTextFile 造一条可在线编辑的纯文本记录。
func sampleTextFile(_ id: Int, size: Int = 5) -> FileItem {
    FileItem(
        id: id, name: "a\(id).txt", originalName: "n\(id).txt", size: size,
        contentType: "text/plain; charset=utf-8", createdAt: "2026-12-01T00:00:00Z")
}

/// filesContext 造一份工具上下文；`api` 默认是没有任何桩的接口，用到了会得到一个明确的失败。
@MainActor
func filesContext(api: APIClient = APIHarness().api, toasts: ToastCenter = ToastCenter()) -> ToolContext {
    ToolContext(
        api: api,
        identity: Identity(email: "me@example.test", canLogout: true, isSuper: true),
        server: ServerInfo(address: ServerAddress("https://box.example.test")!),
        tools: [], toasts: toasts)
}

/// toastMessages 取出某一类提示的全部文字。
@MainActor
func toastMessages(_ toasts: ToastCenter, _ kind: ToastCenter.Kind) -> [String] {
    toasts.toasts.filter { $0.kind == kind }.map(\.message)
}

/// makeTempFile 在临时目录里造一个指定大小的稀疏文件，给上传用；用完要自己删。
/// 用截断而不是真写，上限那几条测试才不会在磁盘与内存里搬 100 MB。
func makeTempFile(named name: String = "up.bin", bytes: Int = 4) throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(name)
    #expect(FileManager.default.createFile(atPath: url.path, contents: nil))
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.truncate(atOffset: UInt64(bytes))
    return url
}

/// FakePasteboard 是内存里的剪贴板；`refuses` 为真时写进去的内容被吞掉，模拟系统不让写。
@MainActor
final class FakePasteboard: PasteboardWriting {
    var refuses = false
    private var stored: String?

    var string: String? {
        get { stored }
        set { if !refuses { stored = newValue } }
    }
}

/// ScriptedFilesAPI 是按剧本回答的假接口：能让读取、翻页、上传各自停在半路，
/// 测试才能在「请求在途」的时候改列表，验证迟到的结果不会盖掉现状。
@MainActor
final class ScriptedFilesAPI: FilesAPI {
    /// 上传这一步的几种剧本。
    enum UploadScript {
        case succeed(FileItem)
        case fail(ApiError)
        /// 一直挂着，直到被取消（取消时抛 `CancellationError`，和真实的网络层一样）。
        case hangUntilCancelled
    }

    /// firstPages 依次回答「读第一页」，用完后一直回最后一项。
    var firstPages: [Result<FilePage, ApiError>]
    var morePages: [Result<FilePage, ApiError>]
    var removeFailure: ApiError?
    var uploadScript: UploadScript = .succeed(sampleFile(99))
    /// contentResults 依次回答「读文本」，用完后一直回最后一项。
    var contentResults: [Result<String, ApiError>] = [.success("")]
    /// saveResult 回答「覆盖保存」。
    var saveResult: Result<FileItem, ApiError> = .failure(ApiError(status: 500, message: "没有设置保存结果"))
    /// progressSteps 是上传开始后依次报告的进度。
    var progressSteps: [Double] = []
    /// holdMore 为真时，翻页请求挂起，直到 `releaseMore()`；`holdRemove` 与 `releaseRemove()` 对删除同理。
    var holdMore = false
    var holdRemove = false
    /// holdFirst 为真时，读第一页的请求挂起（回答已经定好，只是迟迟不交），直到 `releaseFirst()`。
    var holdFirst = false
    /// holdSave 为真时，保存请求挂起，直到 `releaseSave()`。
    var holdSave = false

    private(set) var firstPageLoads = 0
    private(set) var morePageLoads = 0
    private(set) var moreRequestedBefore: [Int] = []
    private(set) var uploadCalls = 0
    private(set) var uploadCancellations = 0
    private(set) var removedNames: [String] = []
    private(set) var readNames: [String] = []
    private(set) var savedContents: [(name: String, content: String)] = []
    private var contentLoads = 0
    private var heldMore: [CheckedContinuation<Void, Never>] = []
    private var heldRemove: [CheckedContinuation<Void, Never>] = []
    private var heldFirst: [CheckedContinuation<Void, Never>] = []
    private var heldSave: [CheckedContinuation<Void, Never>] = []

    var heldMoreCount: Int { heldMore.count }
    var heldRemoveCount: Int { heldRemove.count }
    var heldFirstCount: Int { heldFirst.count }
    var heldSaveCount: Int { heldSave.count }

    init(
        first: [Result<FilePage, ApiError>] = [.success(FilePage(items: [], hasMore: false))],
        more: [Result<FilePage, ApiError>] = [.success(FilePage(items: [], hasMore: false))]
    ) {
        self.firstPages = first
        self.morePages = more
    }

    func releaseMore() {
        let waiting = heldMore
        heldMore = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseRemove() {
        let waiting = heldRemove
        heldRemove = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseFirst() {
        let waiting = heldFirst
        heldFirst = []
        for continuation in waiting { continuation.resume() }
    }

    func releaseSave() {
        let waiting = heldSave
        heldSave = []
        for continuation in waiting { continuation.resume() }
    }

    func list(before: Int?) async throws -> FilePage {
        if let before {
            moreRequestedBefore.append(before)
            let index = min(morePageLoads, morePages.count - 1)
            morePageLoads += 1
            let scripted = morePages[index]
            if holdMore { await withCheckedContinuation { heldMore.append($0) } }
            return try scripted.get()
        }
        let index = min(firstPageLoads, firstPages.count - 1)
        firstPageLoads += 1
        let scripted = firstPages[index]
        if holdFirst { await withCheckedContinuation { heldFirst.append($0) } }
        return try scripted.get()
    }

    func upload(
        fileURL: URL, filename: String, contentType: String, progress: (@Sendable (Double) -> Void)?
    ) async throws -> FileItem {
        uploadCalls += 1
        for step in progressSteps { progress?(step) }
        switch uploadScript {
        case .succeed(let item): return item
        case .fail(let error): throw error
        case .hangUntilCancelled:
            do {
                try await Task.sleep(for: .seconds(3600))
            } catch {
                uploadCancellations += 1
                throw error
            }
            return sampleFile(0)
        }
    }

    func remove(name: String) async throws {
        removedNames.append(name)
        if holdRemove { await withCheckedContinuation { heldRemove.append($0) } }
        if let removeFailure { throw removeFailure }
    }

    func readContent(name: String) async throws -> String {
        readNames.append(name)
        let index = min(contentLoads, contentResults.count - 1)
        contentLoads += 1
        return try contentResults[index].get()
    }

    func saveContent(name: String, content: String) async throws -> FileItem {
        savedContents.append((name: name, content: content))
        if holdSave { await withCheckedContinuation { heldSave.append($0) } }
        return try saveResult.get()
    }
}
