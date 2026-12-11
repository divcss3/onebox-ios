import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolSystem

/// 添加成员与授权应用的对话框，逐条对应 Web 的 `MemberDialog.test.ts`。
/// 时限是兜底：假接口会让请求挂起，哪条守卫坏了本该让断言变红，万一变成死等，一分钟后也要报失败。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MemberEditorModelTests {
    @MainActor
    final class SavedLog {
        var payloads: [MembersPayload] = []
    }

    private func make(
        _ member: Member? = nil, api: ScriptedSystemAPI = ScriptedSystemAPI(), toasts: ToastCenter = ToastCenter(),
        apps: [AssignableApp] = appChoices, log: SavedLog = SavedLog()
    ) -> MemberEditorModel {
        MemberEditorModel(
            member: member, apps: apps, api: api, toasts: toasts, onSaved: { log.payloads.append($0) })
    }

    // MARK: 添加

    @Test("添加：要邮箱，列出每个能授权的应用，一个都没勾")
    func asksForAnEmailAndOffersEveryAppUnticked() {
        let editor = make()
        #expect(editor.isAdding)
        #expect(editor.title == "添加成员")
        #expect(editor.submitTitle == "添加")
        #expect(editor.apps.map(\.title) == ["文件", "Clash", "基金"])
        #expect(editor.apps.allSatisfy { !editor.isChosen($0.id) })
    }

    @Test("邮箱还是空白时不能提交")
    func cannotBeSubmittedWhileTheEmailIsBlank() async {
        let api = ScriptedSystemAPI()
        let editor = make(api: api)
        #expect(!editor.canSubmit)
        editor.email = "   "
        #expect(!editor.canSubmit)
        let saved = await editor.submit()
        #expect(!saved)
        #expect(api.addMemberCalls.isEmpty)
        editor.email = "wife@example.test"
        #expect(editor.canSubmit)
    }

    @Test("添加：邮箱去掉首尾空白，授权按清单的顺序（不是勾选的先后）；提示「已添加」，把新名单交给页面")
    func addsWithTheEmailTrimmedAndTheAppsInListOrder() async {
        let api = ScriptedSystemAPI(addMember: [.value(two)])
        let toasts = ToastCenter()
        let log = SavedLog()
        let editor = make(api: api, toasts: toasts, log: log)
        editor.email = "  wife@example.test  "
        editor.setChosen("clash", true)
        editor.setChosen("files", true)

        let saved = await editor.submit()

        #expect(saved)
        #expect(api.addMemberCalls == [.init(email: "wife@example.test", apps: ["files", "clash"])])
        #expect(log.payloads == [two])
        #expect(toastMessages(toasts, .success) == ["已添加"])
        #expect(editor.failure == nil)
    }

    @Test("一个应用也可以不授权")
    func mayGrantNothingYet() async {
        let api = ScriptedSystemAPI(addMember: [.value(two)])
        let editor = make(api: api)
        editor.email = "wife@example.test"

        await editor.submit()

        #expect(api.addMemberCalls == [.init(email: "wife@example.test", apps: [])])
    }

    @Test("被服务器拒绝：原因写在邮箱框下面，敲的字与勾留着，不弹提示，对话框不关")
    func refusalIsExplainedAndNothingIsLost() async {
        let api = ScriptedSystemAPI(addMember: [.failure(ApiError(status: 400, message: "这个邮箱已经是成员了"))])
        let toasts = ToastCenter()
        let log = SavedLog()
        let editor = make(api: api, toasts: toasts, log: log)
        editor.email = "wife@example.test"
        editor.setChosen("clash", true)

        let saved = await editor.submit()

        #expect(!saved)
        #expect(editor.failure == "这个邮箱已经是成员了")
        #expect(editor.email == "wife@example.test")
        #expect(editor.isChosen("clash"))
        #expect(log.payloads.isEmpty)
        #expect(toasts.toasts.isEmpty)
        #expect(!editor.isSaving)
    }

    @Test("我们自己的服务器答不上来，也写在同一个地方")
    func ourOwnServerNotAnsweringIsExplainedInTheSamePlace() async {
        let editor = make(api: ScriptedSystemAPI(addMember: [.failure(networkDown)]))
        editor.email = "wife@example.test"

        await editor.submit()

        #expect(editor.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("下一次成功，旧的抱怨就没了")
    func forgetsTheComplaintWhenTheNextTryWorks() async {
        let api = ScriptedSystemAPI(
            addMember: [.failure(ApiError(status: 400, message: "这个邮箱已经是成员了")), .value(two)])
        let log = SavedLog()
        let editor = make(api: api, log: log)
        editor.email = "wife@example.test"
        await editor.submit()
        #expect(editor.failure != nil)

        editor.email = "other@example.test"
        let saved = await editor.submit()

        #expect(saved)
        #expect(editor.failure == nil)
        #expect(api.addMemberCalls.count == 2)
        #expect(log.payloads == [two])
    }

    @Test("保存的时候再提交也只发一个请求")
    func oneRequestHoweverManyTimesItIsSubmitted() async {
        let api = ScriptedSystemAPI(addMember: [.hold])
        let editor = make(api: api)
        editor.email = "wife@example.test"
        let first = Task { await editor.submit() }
        #expect(await eventually { api.addMemberScript.heldCount == 1 })
        #expect(editor.isSaving)

        let second = await editor.submit()

        #expect(!second)
        #expect(api.addMemberCalls.count == 1)
        api.addMemberScript.release(with: .success(two))
        #expect(await first.value)
        #expect(!editor.isSaving)
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，这里不写")
    func aGateRefusalIsLeftToTheAuthFlow() async {
        let editor = make(api: ScriptedSystemAPI(addMember: [.failure(ApiError(status: 401, message: "请先登录"))]))
        editor.email = "wife@example.test"

        let saved = await editor.submit()

        #expect(!saved)
        #expect(editor.failure == nil)
    }

    @Test("取消不算失败")
    func cancellationIsNotAFailure() async {
        let editor = make(api: ScriptedSystemAPI(addMember: [.failure(CancellationError())]))
        editor.email = "wife@example.test"

        let saved = await editor.submit()

        #expect(!saved)
        #expect(editor.failure == nil)
        #expect(!editor.isSaving)
    }

    @Test("勾上又取消：回到没勾")
    func tickingAndUntickingGoesBack() {
        let editor = make()
        editor.setChosen("clash", true)
        editor.setChosen("clash", true)
        #expect(editor.chosen == ["clash"], "重复勾上不会重复记")
        editor.setChosen("clash", false)
        #expect(!editor.isChosen("clash"))
    }

    @Test("没有能授权的应用时：清单是空的，仍然能添加")
    func noAppsToGrant() async {
        let api = ScriptedSystemAPI(addMember: [.value(two)])
        let editor = make(api: api, apps: [])
        editor.email = "wife@example.test"

        let saved = await editor.submit()

        #expect(saved)
        #expect(editor.apps.isEmpty)
        #expect(api.addMemberCalls == [.init(email: "wife@example.test", apps: [])])
    }

    // MARK: 改授权

    @Test("改授权：不要邮箱，勾着已有的授权")
    func namesTheMemberInsteadOfAskingForAnEmail() {
        let editor = make(wife)
        #expect(!editor.isAdding)
        #expect(editor.title == "授权应用")
        #expect(editor.submitTitle == "保存")
        #expect(editor.canSubmit, "改授权不用写邮箱")
        #expect(appChoices.map { editor.isChosen($0.id) } == [false, true, true])
    }

    @Test("授权是整体替换：提交的是此刻勾着的全部")
    func replacesTheGrantAsAWhole() async {
        let api = ScriptedSystemAPI(setMemberApps: [.value(two)])
        let toasts = ToastCenter()
        let log = SavedLog()
        let editor = make(wife, api: api, toasts: toasts, log: log)
        editor.setChosen("fund", false)

        let saved = await editor.submit()

        #expect(saved)
        #expect(api.setMemberAppsCalls == [.init(id: 7, apps: ["clash"])])
        #expect(log.payloads == [two])
        #expect(toastMessages(toasts, .success) == ["已保存"])
    }

    @Test("可以把授权全部收回")
    func canTakeEverythingAway() async {
        let api = ScriptedSystemAPI(setMemberApps: [.value(two)])
        let editor = make(wife, api: api)
        editor.setChosen("clash", false)
        editor.setChosen("fund", false)

        await editor.submit()

        #expect(api.setMemberAppsCalls == [.init(id: 7, apps: [])])
    }

    // 界面只认得注册表里有的应用；服务器记着的别的授权（看不到也改不了）原样带上，不能被这次保存悄悄抹掉。
    @Test("界面列不出来的授权原样带上：保存不会悄悄抹掉它")
    func keepsAGrantThePageCannotShow() async {
        let hidden = Member(
            id: 7, email: "wife@example.test", apps: ["meter", "fund"], createdAt: "2026-12-06T10:00:00Z")
        let api = ScriptedSystemAPI(setMemberApps: [.value(two)])
        let editor = make(hidden, api: api)
        editor.setChosen("files", true)
        #expect(appChoices.map { editor.isChosen($0.id) } == [true, false, true])

        await editor.submit()

        #expect(api.setMemberAppsCalls == [.init(id: 7, apps: ["meter", "files", "fund"])])
    }

    @Test("只授权了列不出来的应用，什么都没勾，保存仍带着它")
    func aMemberWithOnlyHiddenGrantsKeepsThem() async {
        let hidden = Member(id: 8, email: "guest@example.test", apps: ["exif"], createdAt: "2026-12-06T10:00:00Z")
        let api = ScriptedSystemAPI(setMemberApps: [.value(two)])
        let editor = make(hidden, api: api)
        #expect(appChoices.allSatisfy { !editor.isChosen($0.id) })

        await editor.submit()

        #expect(api.setMemberAppsCalls == [.init(id: 8, apps: ["exif"])])
    }

    @Test("被拒绝：原因写在对话框里，勾着的留着，对话框不关")
    func refusalIsExplainedInTheDialog() async {
        let api = ScriptedSystemAPI(setMemberApps: [.failure(ApiError(status: 404, message: "成员不存在"))])
        let toasts = ToastCenter()
        let editor = make(wife, api: api, toasts: toasts)
        editor.setChosen("files", true)

        let saved = await editor.submit()

        #expect(!saved)
        #expect(editor.failure == "成员不存在")
        #expect(editor.isChosen("files"))
        #expect(toasts.toasts.isEmpty)
    }
}
