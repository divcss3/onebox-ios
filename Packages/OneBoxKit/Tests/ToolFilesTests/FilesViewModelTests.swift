import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolFiles

/// 列表、翻页、删除与复制链接；上传另见 `FilesUploadTests`。
/// 时限是兜底：这里的假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FilesViewModelTests {
    private func page(_ ids: [Int], hasMore: Bool = false) -> Result<FilePage, ApiError> {
        .success(FilePage(items: ids.map(sampleFile), hasMore: hasMore))
    }

    private func make(
        _ api: ScriptedFilesAPI, toasts: ToastCenter = ToastCenter(), pasteboard: FakePasteboard = FakePasteboard()
    ) -> FilesViewModel {
        FilesViewModel(context: filesContext(toasts: toasts), api: api, pasteboard: pasteboard)
    }

    // MARK: 读第一页

    @Test("加载成功后列表顺序与服务器一致")
    func loadKeepsServerOrder() async {
        let vm = make(ScriptedFilesAPI(first: [page([3, 2, 1], hasMore: true)]))
        await vm.load()
        #expect(vm.files.map(\.id) == [3, 2, 1])
        #expect(vm.hasMore)
        #expect(!vm.refreshFailed)
    }

    @Test("第一次就失败：进入失败态并带服务器的原话，重试成功后恢复")
    func firstLoadFailureThenRetry() async {
        let api = ScriptedFilesAPI(first: [.failure(ApiError(status: 500, message: "文件服务出错了")), page([1])])
        let vm = make(api)
        await vm.load()
        #expect(vm.listState.failureMessage == "文件服务出错了")
        #expect(vm.files.isEmpty)
        await vm.load()
        #expect(vm.files.map(\.id) == [1])
        #expect(vm.listState.failureMessage == nil)
    }

    @Test("已有数据时刷新失败：旧列表原样保留，只标记刷新失败，不进失败态")
    func refreshFailureKeepsStaleList() async {
        let api = ScriptedFilesAPI(first: [page([2, 1]), .failure(ApiError(status: 0, message: "网络连接失败"))])
        let vm = make(api)
        await vm.load()
        await vm.load()
        #expect(vm.files.map(\.id) == [2, 1])
        #expect(vm.refreshFailed)
        #expect(vm.listState.failureMessage == nil)
    }

    @Test("刷新成功后清掉「刷新失败」的标记")
    func refreshSuccessClearsStaleMark() async {
        let api = ScriptedFilesAPI(first: [page([1]), .failure(ApiError(status: 0, message: "x")), page([2, 1])])
        let vm = make(api)
        await vm.load()
        await vm.load()
        #expect(vm.refreshFailed)
        await vm.load()
        #expect(!vm.refreshFailed)
        #expect(vm.files.map(\.id) == [2, 1])
    }

    @Test("两次读取重叠：先发出的那次晚到，不能盖掉后一次的结果")
    func staleFirstPageIsDropped() async {
        let api = ScriptedFilesAPI(first: [page([1]), page([9, 8])])
        let vm = make(api)
        api.holdFirst = true
        let slow = Task { await vm.load() }
        #expect(await eventually { api.heldFirstCount == 1 })
        api.holdFirst = false

        await vm.load()
        api.releaseFirst()
        await slow.value

        #expect(vm.files.map(\.id) == [9, 8])
        #expect(!vm.refreshFailed)
    }

    @Test("刷新所在的任务被取消（下拉松手）时，读取照样做完")
    func loadSurvivesCallerCancellation() async {
        let api = ScriptedFilesAPI(first: [page([5])])
        let vm = make(api)
        let caller = Task { await vm.load() }
        caller.cancel()
        await caller.value
        #expect(vm.files.map(\.id) == [5])
    }

    // MARK: 翻页

    @Test("加载更多接在列表后面，并按最后一条的编号去要")
    func loadMoreAppends() async {
        let api = ScriptedFilesAPI(first: [page([3, 2], hasMore: true)], more: [page([1])])
        let vm = make(api)
        await vm.load()
        await vm.loadMore()
        #expect(vm.files.map(\.id) == [3, 2, 1])
        #expect(!vm.hasMore)
        #expect(api.moreRequestedBefore == [2])
    }

    @Test("删掉已加载的最后一项后再翻页：从新的最后一项接着取")
    func loadMoreContinuesFromTheLastFileLeft() async {
        let api = ScriptedFilesAPI(first: [page([3, 2], hasMore: true)], more: [page([1])])
        let vm = make(api)
        await vm.load()
        await vm.delete(sampleFile(2))
        await vm.loadMore()
        #expect(api.moreRequestedBefore == [3])
        #expect(vm.files.map(\.id) == [3, 1])
    }

    @Test("等待下一页期间删掉的项，下一页回来后不会复活")
    func loadMoreAppendsToCurrentList() async {
        let api = ScriptedFilesAPI(first: [page([3, 2], hasMore: true)], more: [page([1])])
        let vm = make(api)
        await vm.load()
        api.holdMore = true
        let more = Task { await vm.loadMore() }
        #expect(await eventually { api.heldMoreCount == 1 })
        await vm.delete(sampleFile(3))
        api.releaseMore()
        await more.value
        #expect(vm.files.map(\.id) == [2, 1])
    }

    @Test("等待下一页期间整页重读：旧的下一页作废，不接在新列表后面")
    func staleMorePageIsDropped() async {
        let api = ScriptedFilesAPI(first: [page([3, 2], hasMore: true), page([9])], more: [page([1])])
        let vm = make(api)
        await vm.load()
        api.holdMore = true
        let more = Task { await vm.loadMore() }
        #expect(await eventually { api.heldMoreCount == 1 })
        await vm.load()
        api.releaseMore()
        await more.value
        #expect(vm.files.map(\.id) == [9])
        #expect(!vm.loadingMore)
    }

    @Test("翻页失败：只弹服务器的话，已有列表与「加载更多」都保留")
    func loadMoreFailureKeepsList() async {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(
            first: [page([2], hasMore: true)], more: [.failure(ApiError(status: 500, message: "下一页读不出来"))])
        let vm = make(api, toasts: toasts)
        await vm.load()
        await vm.loadMore()
        #expect(vm.files.map(\.id) == [2])
        #expect(vm.hasMore)
        #expect(!vm.loadingMore)
        #expect(toastMessages(toasts, .error) == ["下一页读不出来"])
    }

    @Test("翻页在途时不重复请求")
    func loadMoreIsNotReentrant() async {
        let api = ScriptedFilesAPI(first: [page([2], hasMore: true)], more: [page([1])])
        let vm = make(api)
        await vm.load()
        api.holdMore = true
        let first = Task { await vm.loadMore() }
        #expect(await eventually { api.heldMoreCount == 1 })
        // 第一次已经挂在半路，之后的请求不再挂起：守卫要是坏了，第二次会多发一个请求、让断言变红，而不是把测试卡死。
        api.holdMore = false
        await vm.loadMore()
        api.releaseMore()
        await first.value
        #expect(api.morePageLoads == 1)
    }

    @Test("没有更多时翻页什么也不做")
    func loadMoreWithoutMoreIsNoop() async {
        let api = ScriptedFilesAPI(first: [page([1])])
        let vm = make(api)
        await vm.load()
        await vm.loadMore()
        #expect(api.morePageLoads == 0)
    }

    // MARK: 删除

    @Test("删除成功：本地移除并提示「已删除」，请求带的是公开名")
    func deleteSuccess() async {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(first: [page([2, 1])])
        let vm = make(api, toasts: toasts)
        await vm.load()
        let removed = await vm.delete(sampleFile(2))
        #expect(removed)
        #expect(vm.files.map(\.id) == [1])
        #expect(api.removedNames == ["a2.bin"])
        #expect(toastMessages(toasts, .success) == [FilesMessages.deleted])
    }

    @Test("删除失败：列表不动，弹服务器的话")
    func deleteFailure() async {
        let toasts = ToastCenter()
        let api = ScriptedFilesAPI(first: [page([2, 1])])
        api.removeFailure = ApiError(status: 404, message: "文件不存在")
        let vm = make(api, toasts: toasts)
        await vm.load()
        let removed = await vm.delete(sampleFile(2))
        #expect(!removed)
        #expect(vm.files.map(\.id) == [2, 1])
        #expect(vm.deletingIDs.isEmpty)
        #expect(toastMessages(toasts, .error) == ["文件不存在"])
    }

    @Test("同一项正在删除时再要删：忽略，只发一个请求；删完后「正在删除」清空")
    func deleteIsNotReentrant() async {
        let api = ScriptedFilesAPI(first: [page([2, 1])])
        let vm = make(api)
        await vm.load()
        api.holdRemove = true
        let first = Task { await vm.delete(sampleFile(2)) }
        #expect(await eventually { api.heldRemoveCount == 1 })
        #expect(vm.deletingIDs == [2])

        // 同上：第一次已经挂住，之后的删除不再挂起，守卫坏了只会多发请求、让断言变红。
        api.holdRemove = false
        let second = await vm.delete(sampleFile(2))
        api.releaseRemove()

        #expect(!second)
        #expect(await first.value)
        #expect(api.removedNames == ["a2.bin"])
        #expect(vm.deletingIDs.isEmpty)
        #expect(vm.files.map(\.id) == [1])
    }

    @Test("删光已加载的、服务器上还有更旧的：从头重读，不留空列表")
    func reloadAfterDeletingEverythingLoaded() async {
        let api = ScriptedFilesAPI(first: [page([1], hasMore: true), page([3, 2])])
        let vm = make(api)
        await vm.load()
        await vm.delete(sampleFile(1))
        #expect(vm.files.map(\.id) == [3, 2])
        #expect(api.firstPageLoads == 2)
    }

    @Test("删光了而且服务器上也没有更多：直接是空列表，不重读")
    func deletingLastItemShowsEmptyList() async {
        let api = ScriptedFilesAPI(first: [page([1])])
        let vm = make(api)
        await vm.load()
        await vm.delete(sampleFile(1))
        #expect(vm.files.isEmpty)
        #expect(vm.listState.value != nil)
        #expect(api.firstPageLoads == 1)
    }

    // MARK: 在线编辑

    @Test("编辑保存后只替换这一项的大小等字段，公开名与列表顺序不变")
    func editorSaveReplacesTheRow() async {
        let original = sampleTextFile(7)
        let updated = sampleTextFile(7, size: 11)
        let api = ScriptedFilesAPI(first: [.success(FilePage(items: [original, sampleFile(2)], hasMore: false))])
        api.contentResults = [.success("hello")]
        api.saveResult = .success(updated)
        let toasts = ToastCenter()
        let vm = make(api, toasts: toasts)
        await vm.load()

        let editor = vm.makeEditor(for: original)
        await editor.load()
        editor.draft = "hello world"
        let saved = await editor.save()

        #expect(saved)
        #expect(vm.files.map(\.id) == [7, 2])
        #expect(vm.files.first == updated)
        #expect(vm.files.first?.name == original.name)
        #expect(api.savedContents.first?.name == original.name)
        #expect(toastMessages(toasts, .success) == [FilesMessages.saved])
    }

    // MARK: 复制链接

    @Test("复制链接：剪贴板里是同源的公开地址，并提示「已复制链接」")
    func copyLink() {
        let toasts = ToastCenter()
        let pasteboard = FakePasteboard()
        let vm = make(ScriptedFilesAPI(), toasts: toasts, pasteboard: pasteboard)
        vm.copyLink(for: sampleFile(7))
        #expect(pasteboard.string == "https://box.example.test/file/a7.bin")
        #expect(toastMessages(toasts, .success) == [FilesMessages.linkCopied])
    }

    @Test("系统不让写剪贴板：说明写不进去，不假装成功")
    func copyLinkFailureSaysSo() {
        let toasts = ToastCenter()
        let pasteboard = FakePasteboard()
        pasteboard.refuses = true
        let vm = make(ScriptedFilesAPI(), toasts: toasts, pasteboard: pasteboard)
        vm.copyLink(for: sampleFile(7))
        #expect(toastMessages(toasts, .error) == [FilesMessages.copyFailed])
        #expect(toastMessages(toasts, .success).isEmpty)
    }
}
