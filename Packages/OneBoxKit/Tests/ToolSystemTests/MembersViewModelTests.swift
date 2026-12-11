import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 成员页：名单怎么写、读取的几种结果、删除，逐条对应 Web 的 `MembersPanel.test.ts`。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MembersViewModelTests {
    private func make(
        _ api: ScriptedSystemAPI, toasts: ToastCenter = ToastCenter(), tools: [ToolMeta] = registry
    ) -> MembersViewModel {
        MembersViewModel(context: systemContext(toasts: toasts, tools: tools), api: api)
    }

    private func loaded(
        _ payload: MembersPayload = two, toasts: ToastCenter = ToastCenter(), tools: [ToolMeta] = registry,
        remove: [Script<MembersPayload>.Step] = [.failure(ApiError(status: 500, message: "没有给删除准备剧本"))]
    ) async -> (MembersViewModel, ScriptedSystemAPI) {
        let api = ScriptedSystemAPI(members: [.value(payload)], removeMember: remove)
        let vm = make(api, toasts: toasts, tools: tools)
        await vm.load()
        return (vm, api)
    }

    // MARK: 名单

    @Test("名单里写着超管的邮箱，其后是每个成员，顺序就是服务器给的")
    func listsTheAdministratorAndTheMembers() async {
        let (vm, _) = await loaded()
        #expect(vm.payload?.superEmail == "me@example.test")
        #expect(vm.payload?.members.map(\.email) == ["wife@example.test", "kid@example.test"])
    }

    @Test("每个成员后面写着授权的应用，用页面上的名字、按应用的顺序")
    func summaryUsesTheNamesInTheOrderOfTheApps() async {
        let (vm, _) = await loaded()
        #expect(vm.summary(of: wife) == "Clash、基金")
        #expect(vm.summary(of: kid) == "没有授权应用")
    }

    @Test("页面没有名字的应用不写出来")
    func doesNotNameAnAppThePageHasNoNameFor() async {
        let meter = Member(id: 3, email: "meter@example.test", apps: ["meter"], createdAt: "2026-12-06T10:00:00Z")
        let (vm, _) = await loaded(membersPayload(meter))
        #expect(vm.summary(of: meter) == "没有授权应用")
    }

    @Test("授权清单：服务器说能授权的、页面认得的，按注册表的顺序；超管专用的应用不在里面")
    func assignableIsWhatTheServerSaysAndThePageKnows() async {
        let (vm, _) = await loaded(nobody)
        #expect(vm.assignable.map(\.id) == ["files", "clash", "fund"])
        #expect(vm.assignable.map(\.title) == ["文件", "Clash", "基金"])
    }

    @Test("服务器要是把超管专用的应用也列了出来，页面也不提供")
    func neverOffersASuperOnlyApp() async {
        let loud = MembersPayload(superEmail: "me@example.test", members: [], apps: ["files", "system"])
        let (vm, _) = await loaded(loud)
        #expect(vm.assignable.map(\.id) == ["files"])
    }

    @Test("还没有成员：只有超管一行，名单是空的")
    func nobodyYet() async {
        let (vm, _) = await loaded(nobody)
        #expect(vm.payload?.members.isEmpty == true)
        #expect(vm.phase == .ready(nobody))
    }

    // MARK: 读取

    @Test("答案回来之前是「加载中」，没有名单")
    func loadingUntilTheServerAnswers() async {
        let api = ScriptedSystemAPI(members: [.hold])
        let vm = make(api)
        let loading = Task { await vm.load() }
        #expect(await eventually { api.membersScript.heldCount == 1 })

        #expect(vm.phase == .loading)
        #expect(vm.payload == nil)

        api.membersScript.release(with: .success(two))
        await loading.value
    }

    @Test("读失败：写服务器的原话；重试读到了就换成名单")
    func loadFailureThenRetry() async {
        let api = ScriptedSystemAPI(members: [.failure(networkDown), .value(two)])
        let vm = make(api)

        await vm.load()
        #expect(vm.phase == .failed("网络连接失败，请检查网络后重试"))
        #expect(vm.payload == nil)

        await vm.load()
        #expect(vm.phase == .ready(two))
    }

    @Test("重试的时候先回到「加载中」，不停在上一次的错误上")
    func retryGoesBackToLoadingFirst() async {
        let api = ScriptedSystemAPI(members: [.failure(networkDown), .hold])
        let vm = make(api)
        await vm.load()
        let again = Task { await vm.load() }
        #expect(await eventually { api.membersScript.heldCount == 1 })

        #expect(vm.phase == .loading)

        api.membersScript.release(with: .success(two))
        await again.value
    }

    // 开发机上的身份交给上游核实，名单在上游：这不是故障，只是告诉去哪里管，所以没有「重试」也没有「添加成员」。
    @Test("这台服务器没有名单（409）：只说明名单在哪里，不是故障")
    func onlyPointsToWhereTheListIsKept() async {
        let upstream = "成员名单在上游服务器上，请到那边的「系统管理」里管理"
        let api = ScriptedSystemAPI(members: [.failure(ApiError(status: 409, code: 409, message: upstream))])
        let vm = make(api)

        await vm.load()

        #expect(vm.phase == .upstream(upstream))
        #expect(vm.payload == nil)
    }

    @Test("别的错误（比如 500）仍是故障，不会被当成「名单在上游」")
    func otherErrorsAreFailures() async {
        let api = ScriptedSystemAPI(members: [.failure(ApiError(status: 500, message: "服务器开小差了"))])
        let vm = make(api)
        await vm.load()
        #expect(vm.phase == .failed("服务器开小差了"))
    }

    @Test("已经有名单时重读失败：留着旧名单，不换成一条错误")
    func aFailedRefreshKeepsTheList() async {
        let api = ScriptedSystemAPI(members: [.value(two), .failure(networkDown)])
        let vm = make(api)
        await vm.load()

        await vm.load()

        #expect(vm.phase == .ready(two))
    }

    @Test("第一次出现才读一次：退回再进来不重读")
    func loadsOnlyOnTheFirstAppearance() async {
        let api = ScriptedSystemAPI(members: [.value(two)])
        let vm = make(api)

        await vm.loadIfNeeded()
        await vm.loadIfNeeded()

        #expect(api.membersCalls == 1)
    }

    @Test("被取消的读取不算读过：下次出现再读")
    func aCancelledLoadIsNotCountedAsDone() async {
        let api = ScriptedSystemAPI(members: [.failure(CancellationError()), .value(two)])
        let vm = make(api)

        await vm.loadIfNeeded()
        #expect(vm.phase == .loading)
        await vm.loadIfNeeded()

        #expect(api.membersCalls == 2)
        #expect(vm.phase == .ready(two))
    }

    @Test("读取是静默的：失败不弹提示")
    func loadFailureDoesNotToast() async {
        let toasts = ToastCenter()
        let vm = make(ScriptedSystemAPI(members: [.failure(networkDown)]), toasts: toasts)
        await vm.load()
        #expect(toasts.toasts.isEmpty)
    }

    // MARK: 删除

    @Test("删除：只发一个请求，换上服务器回的名单，提示「已删除」")
    func removesTheMemberAndShowsTheListTheServerSent() async {
        let toasts = ToastCenter()
        let (vm, api) = await loaded(toasts: toasts, remove: [.value(membersPayload(kid))])

        await vm.remove(wife)

        #expect(api.removeMemberCalls == [7])
        #expect(vm.payload?.members == [kid])
        #expect(toastMessages(toasts, .success) == ["已删除"])
        #expect(vm.removingID == nil)
    }

    // 失败的提示是服务器的原话；这一行留在原处，可以再删一次。
    @Test("删除失败：名单不变，弹服务器的原话，不说「已删除」")
    func leavesTheListAsItWasWhenRemovingFails() async {
        let toasts = ToastCenter()
        let (vm, _) = await loaded(
            toasts: toasts, remove: [.failure(ApiError(status: 500, code: 500, message: "服务器开小差了"))])

        await vm.remove(wife)

        #expect(vm.payload == two)
        #expect(toastMessages(toasts, .error) == ["服务器开小差了"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.removingID == nil)
    }

    @Test("按几次确认都只删一次，删的时候说得出在删谁")
    func removesOnceHoweverManyTimesItIsConfirmed() async {
        let (vm, api) = await loaded(remove: [.hold])
        let first = Task { await vm.remove(wife) }
        #expect(await eventually { api.removeMemberScript.heldCount == 1 })
        #expect(vm.removingID == 7)

        await vm.remove(wife)
        await vm.remove(kid)

        #expect(api.removeMemberCalls == [7])
        api.removeMemberScript.release(with: .success(membersPayload(kid)))
        await first.value
        #expect(vm.removingID == nil)
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，不弹提示")
    func aGateRefusalIsLeftToTheAuthFlow() async {
        let toasts = ToastCenter()
        let (vm, _) = await loaded(
            toasts: toasts, remove: [.failure(ApiError(status: 401, message: "请先登录"))])

        await vm.remove(wife)

        #expect(toasts.toasts.isEmpty)
        #expect(vm.payload == two)
    }

    @Test("删除带回的新名单作废在途的读取：晚到的旧名单盖不掉刚改好的")
    func aLateReadNeverLandsOverTheListAModificationReturned() async {
        let api = ScriptedSystemAPI(members: [.hold], removeMember: [.value(membersPayload(kid))])
        let vm = make(api)
        let reading = Task { await vm.load() }
        #expect(await eventually { api.membersScript.heldCount == 1 })

        await vm.remove(wife)
        api.membersScript.release(with: .success(two))
        await reading.value

        #expect(vm.payload?.members == [kid])
    }

    // MARK: 对话框的模型

    @Test("给添加造的对话框：清单是此刻的授权清单，什么都没勾；保存后名单换成它带回来的")
    func theEditorForAddingSharesTheList() async {
        let api = ScriptedSystemAPI(members: [.value(nobody)], addMember: [.value(two)])
        let vm = make(api)
        await vm.load()

        let editor = vm.makeEditor(for: nil)
        editor.email = "wife@example.test"
        editor.setChosen("clash", true)
        let saved = await editor.submit()

        #expect(saved)
        #expect(editor.apps.map(\.id) == ["files", "clash", "fund"])
        #expect(api.addMemberCalls == [.init(email: "wife@example.test", apps: ["clash"])])
        #expect(vm.payload == two)
    }

    @Test("给某个成员改授权造的对话框：勾着他已有的授权")
    func theEditorForAMemberStartsWithTheirGrant() async {
        let (vm, _) = await loaded()
        let editor = vm.makeEditor(for: wife)
        #expect(editor.isChosen("clash"))
        #expect(editor.isChosen("fund"))
        #expect(!editor.isChosen("files"))
    }
}
