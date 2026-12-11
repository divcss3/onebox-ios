import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFiles

/// 上传：本地拦截、进度、成功插队、失败、取消与重入。时限是兜底，理由同 `FilesViewModelTests`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FilesUploadTests {
    private func make(_ api: ScriptedFilesAPI, toasts: ToastCenter = ToastCenter()) -> FilesViewModel {
        FilesViewModel(context: filesContext(toasts: toasts), api: api, pasteboard: FakePasteboard())
    }

    private func loaded(_ api: ScriptedFilesAPI, toasts: ToastCenter = ToastCenter()) async -> FilesViewModel {
        let vm = make(api, toasts: toasts)
        await vm.load()
        return vm
    }

    private func startUpload(_ vm: FilesViewModel, file: URL, name: String = "up.bin") {
        vm.upload(fileURL: file, filename: name, contentType: "application/octet-stream")
    }

    @Test("超过 100 MB 在本地拦下：不发请求，弹「文件不能超过 100 MB」")
    func tooLargeIsRefusedLocally() async throws {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI()
        let vm = await loaded(api, toasts: toasts)
        let big = try makeTempFile(bytes: Timeouts.maxUploadBytes + 1)
        defer { try? FileManager.default.removeItem(at: big) }
        startUpload(vm, file: big)
        #expect(api.uploadCalls == 0)
        #expect(!vm.uploading)
        #expect(toastMessages(toasts, .error) == [FilesMessages.uploadTooLarge])
    }

    @Test("恰好 100 MB 放行")
    func exactlyTheLimitIsAllowed() async throws {
        let api = ScriptedFilesAPI()
        let vm = await loaded(api)
        let file = try makeTempFile(bytes: Timeouts.maxUploadBytes)
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { api.uploadCalls == 1 && !vm.uploading })
    }

    @Test("上传成功：新文件插到最前，提示「已上传」，进度与上传中都复位")
    func uploadSuccessInsertsAtFront() async throws {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(first: [.success(FilePage(items: [sampleFile(2), sampleFile(1)], hasMore: true))])
        api.uploadScript = .succeed(sampleFile(50))
        let vm = await loaded(api, toasts: toasts)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(vm.uploading)
        #expect(await eventually { !vm.uploading })
        #expect(vm.files.map(\.id) == [50, 2, 1])
        #expect(vm.hasMore)
        #expect(vm.uploadProgress == nil)
        #expect(toastMessages(toasts, .success) == [FilesMessages.uploaded])
    }

    @Test("空列表里上传成功：这一项成为唯一的一项，不再是空列表")
    func uploadIntoAnEmptyList() async throws {
        let api = ScriptedFilesAPI()
        api.uploadScript = .succeed(sampleFile(50))
        let vm = await loaded(api)
        #expect(vm.files.isEmpty)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { vm.files.map(\.id) == [50] })
        #expect(!vm.hasMore)
    }

    @Test("上传中显示传输层报告的进度，越界的值夹回 0…1", arguments: [(0.5, 0.5), (1.7, 1.0), (-0.2, 0.0)])
    func uploadReportsProgress(reported: Double, shown: Double) async throws {
        let api = ScriptedFilesAPI()
        api.progressSteps = [reported]
        api.uploadScript = .hangUntilCancelled
        let vm = await loaded(api)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { vm.uploadProgress == shown })
        vm.cancelUpload()
    }

    @Test("上传失败：列表不动，弹服务器的话，可以再传")
    func uploadFailureKeepsList() async throws {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(first: [.success(FilePage(items: [sampleFile(1)], hasMore: false))])
        api.uploadScript = .fail(ApiError(status: 413, message: "文件太大了"))
        let vm = await loaded(api, toasts: toasts)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { !vm.uploading && api.uploadCalls == 1 })
        #expect(vm.files.map(\.id) == [1])
        #expect(toastMessages(toasts, .error) == ["文件太大了"])
        api.uploadScript = .succeed(sampleFile(2))
        startUpload(vm, file: file)
        #expect(await eventually { vm.files.map(\.id) == [2, 1] })
    }

    @Test("上传中再选文件被忽略：不会同时传两份")
    func secondUploadWhileUploadingIsIgnored() async throws {
        let api = ScriptedFilesAPI()
        api.uploadScript = .hangUntilCancelled
        let vm = await loaded(api)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        startUpload(vm, file: file)
        #expect(await eventually { api.uploadCalls >= 1 })
        #expect(api.uploadCalls == 1)
        vm.cancelUpload()
    }

    @Test("取消上传：不弹错，列表不动，立刻能再传")
    func cancelUpload() async throws {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(first: [.success(FilePage(items: [sampleFile(1)], hasMore: false))])
        api.uploadScript = .hangUntilCancelled
        let vm = await loaded(api, toasts: toasts)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { api.uploadCalls == 1 })
        vm.cancelUpload()
        #expect(!vm.uploading)
        #expect(vm.uploadProgress == nil)
        #expect(await eventually { api.uploadCancellations == 1 })
        #expect(toasts.toasts.isEmpty)
        #expect(vm.files.map(\.id) == [1])
    }

    @Test("取消后马上开始新的上传：旧上传的收尾不能把新的标成已结束")
    func cancelledUploadCannotTouchTheNextOne() async throws {
        let api = ScriptedFilesAPI()
        api.uploadScript = .hangUntilCancelled
        let vm = await loaded(api)
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { api.uploadCalls == 1 })
        vm.cancelUpload()
        startUpload(vm, file: file)
        #expect(await eventually { api.uploadCalls == 2 && api.uploadCancellations == 1 })
        #expect(vm.uploading)
        vm.cancelUpload()
    }

    @Test("列表还没读出来时上传成功：不凭空造出一份列表")
    func uploadBeforeListLoadedDoesNotInventAList() async throws {
        let api = ScriptedFilesAPI(first: [.failure(ApiError(status: 500, message: "读不出来"))])
        api.uploadScript = .succeed(sampleFile(8))
        let vm = make(api)
        await vm.load()
        let file = try makeTempFile()
        defer { try? FileManager.default.removeItem(at: file) }
        startUpload(vm, file: file)
        #expect(await eventually { !vm.uploading && api.uploadCalls == 1 })
        #expect(vm.files.isEmpty)
        #expect(vm.listState.failureMessage == "读不出来")
    }
}
