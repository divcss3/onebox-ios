import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFiles

/// 在线编辑：读出内容、本地校验、覆盖保存与失败。时限是兜底，理由同 `FilesViewModelTests`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FilesEditorModelTests {
    private func make(
        _ api: ScriptedFilesAPI, toasts: ToastCenter = ToastCenter(),
        onSaved: @escaping @MainActor (FileItem) -> Void = { _ in }
    ) -> FilesEditorModel {
        FilesEditorModel(file: sampleTextFile(7), api: api, context: filesContext(toasts: toasts), onSaved: onSaved)
    }

    @Test("读出内容后进入可编辑状态，请求带的是公开名")
    func loadSuccess() async {
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello\n世界")]
        let model = make(api)
        #expect(model.loadState.isLoading)

        await model.load()

        #expect(model.loadState.value == "hello\n世界")
        #expect(model.draft == "hello\n世界")
        #expect(api.readNames == ["a7.txt"])
        #expect(model.canSave)
    }

    @Test("读失败写明原因，重试成功后恢复")
    func loadFailureThenRetry() async {
        let api = ScriptedFilesAPI()
        api.contentResults = [
            .failure(ApiError(status: 500, message: "读不出来")),
            .success("ok"),
        ]
        let model = make(api)

        await model.load()
        #expect(model.loadState.failureMessage == "读不出来")
        #expect(model.draft.isEmpty)
        #expect(!model.canSave)

        await model.load()
        #expect(model.loadState.failureMessage == nil)
        #expect(model.draft == "ok")
        #expect(model.canSave)
        #expect(api.readNames == ["a7.txt", "a7.txt"])
    }

    @Test("清空内容不能保存：提示「文件是空的」，不发请求")
    func emptyDraftIsRefused() async {
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello")]
        let model = make(api)
        await model.load()
        model.draft = ""

        #expect(model.validationMessage == FilesMessages.emptyContent)
        #expect(!model.canSave)
        #expect(await model.save() == false)
        #expect(api.savedContents.isEmpty)
    }

    @Test("超过 5 MB 在本地拦下：不发请求，弹提示")
    func tooLargeIsRefusedLocally() async {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello")]
        let model = make(api, toasts: toasts)
        await model.load()
        model.draft = String(repeating: "a", count: Timeouts.maxEditBytes + 1)

        #expect(await model.save() == false)
        #expect(api.savedContents.isEmpty)
        #expect(toastMessages(toasts, .error) == [FilesMessages.editTooLarge])
    }

    @Test("保存成功：把整份内容覆盖回原文件，提示「已保存」并交回更新后的记录")
    func saveSuccess() async {
        let updated = sampleTextFile(7, size: 11)
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello")]
        api.saveResult = .success(updated)
        var handedBack: FileItem?
        let model = make(api, toasts: toasts) { handedBack = $0 }
        await model.load()
        model.draft = "hello world"

        let saved = await model.save()

        #expect(saved)
        #expect(api.savedContents.count == 1)
        #expect(api.savedContents.first?.name == "a7.txt")
        #expect(api.savedContents.first?.content == "hello world")
        #expect(handedBack == updated)
        #expect(toastMessages(toasts, .success) == [FilesMessages.saved])
        #expect(!model.saving)
    }

    @Test("保存失败：弹服务器的话，草稿留着，可以再试")
    func saveFailureKeepsDraft() async {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello")]
        api.saveResult = .failure(ApiError(status: 500, message: "服务器内部错误"))
        var handedBack = false
        let model = make(api, toasts: toasts) { _ in handedBack = true }
        await model.load()
        model.draft = "changed"

        #expect(await model.save() == false)
        #expect(model.draft == "changed")
        #expect(!model.saving)
        #expect(!handedBack)
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(toastMessages(toasts, .error) == ["服务器内部错误"])
    }

    @Test("保存途中不能再保存或改内容，结束后恢复")
    func savingIsNotReentrant() async {
        let api = ScriptedFilesAPI()
        api.contentResults = [.success("hello")]
        api.saveResult = .success(sampleTextFile(7, size: 11))
        let model = make(api)
        await model.load()
        model.draft = "changed"
        api.holdSave = true

        let first = Task { await model.save() }
        #expect(await eventually { api.heldSaveCount == 1 })
        #expect(model.saving)
        #expect(!model.canSave)

        #expect(await model.save() == false)
        api.releaseSave()

        #expect(await first.value)
        #expect(!model.saving)
        #expect(api.savedContents.count == 1)
    }
}
