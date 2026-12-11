import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 账号与定时保存之后页面怎么变、怎么删账号、怎么造表单，逐条对应 Web 的 `RewardsView.test.ts` 里编辑的那几段。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RewardsEditingTests {
    private func make(_ api: ScriptedRewardsAPI, toasts: ToastCenter = ToastCenter()) -> RewardsViewModel {
        RewardsViewModel(context: rewardsContext(toasts: toasts), api: api, clock: ManualClock())
    }

    /// loaded 造好视图模型并读到第一份总览。
    private func loaded(_ api: ScriptedRewardsAPI, toasts: ToastCenter = ToastCenter()) async -> RewardsViewModel {
        let vm = make(api, toasts: toasts)
        await vm.fetchOverview()
        return vm
    }

    /// finishReads 放行被挂起的 `count` 次读取并等它们收场，免得测试结束时留下悬着的请求。
    private func finishReads(_ api: ScriptedRewardsAPI, count: Int = 1) async {
        #expect(await eventually { api.holdOverview.count == count })
        api.holdOverview.release()
        for _ in 0..<5 { await Task.yield() }
    }

    private func twoAccounts() -> [Account] {
        [sampleAccount(1, stats: sampleStats(balance: 500)), sampleAccount(2, email: "bob@example.test")]
    }

    // MARK: 保存账号之后

    @Test("新增保存之后：新账号排在最后，标出「待应用」，再去读一次真实状态")
    func aCreatedAccountIsAppendedAndPending() async {
        let server = sampleOverview(pendingApply: true, accounts: twoAccounts() + [sampleAccount(3)])
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: twoAccounts())), .success(server)])
        let vm = await loaded(api)
        api.holdOverview.isOn = true
        vm.accountSaved(sampleAccount(3, email: "carol@example.test"), created: true)
        #expect(vm.overview?.accounts.map(\.index) == [1, 2, 3], "不等读完，页面马上就是新的")
        #expect(vm.overview?.accounts.last?.email == "carol@example.test")
        #expect(vm.overview?.pendingApply == true)
        #expect(vm.isPending)

        #expect(await eventually { api.holdOverview.count == 1 })
        api.holdOverview.release()
        #expect(await eventually { vm.overview == server })
        #expect(api.overviewCalls == 2)
    }

    @Test("修改保存之后：换成服务器回的样子，保留它原来的统计（回应里没有统计），别的账号不动")
    func anEditedAccountKeepsItsStats() async {
        let stats = sampleStats(balance: 500)
        let accounts = [
            sampleAccount(1, stats: stats), sampleAccount(2, email: "bob@example.test", stats: sampleStats(balance: 7)),
        ]
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: accounts))])
        let vm = await loaded(api)
        api.holdOverview.isOn = true
        vm.accountSaved(sampleAccount(1, email: "alice@example.test", geoLocale: "CN"), created: false)
        let first = vm.overview?.accounts[0]
        #expect(first?.email == "alice@example.test")
        #expect(first?.geoLocale == "CN")
        #expect(first?.stats == stats)
        #expect(vm.overview?.accounts[1] == accounts[1])
        #expect(vm.overview?.accounts.count == 2)
        #expect(vm.overview?.pendingApply == true)
        await finishReads(api)
    }

    @Test("保存之后在路上的旧读取不能把页面改回去：最后站住的是保存之后读到的")
    func aStaleReadCannotRevertTheSave() async {
        let before = sampleOverview(accounts: twoAccounts())
        let after = sampleOverview(pendingApply: true, accounts: twoAccounts() + [sampleAccount(3)])
        let api = ScriptedRewardsAPI(overviews: [.success(before), .success(before), .success(after)])
        let vm = await loaded(api)
        api.holdOverview.isOn = true
        let stale = Task { await vm.refresh() }
        #expect(await eventually { api.holdOverview.count == 1 })

        vm.accountSaved(sampleAccount(3), created: true)
        #expect(await eventually { api.holdOverview.count == 2 })
        api.holdOverview.release()
        await stale.value
        #expect(await eventually { vm.overview == after })
    }

    @Test("旧读取的回包赶在新读取发出之前到达：页面也不能退回保存之前的样子")
    func aStaleReadLandingBeforeTheNewReadStartsCannotRevertTheSave() async {
        let before = sampleOverview(accounts: twoAccounts())
        let after = sampleOverview(pendingApply: true, accounts: twoAccounts() + [sampleAccount(3)])
        let api = ScriptedRewardsAPI(overviews: [.success(before), .success(before), .success(after)])
        let vm = await loaded(api)
        api.holdOverview.isOn = true
        let stale = Task { await vm.refresh() }
        #expect(await eventually { api.holdOverview.count == 1 })

        // 回包已经放行，却要等测试让出执行权才会被处理；保存紧接着发生，此刻新的读取还没来得及发出。
        // 保存时就得把在途的读取作废，不能指望新读取发出时顺带作废它。
        api.holdOverview.releaseFirst()
        vm.accountSaved(sampleAccount(3), created: true)
        await stale.value
        #expect(vm.overview?.accounts.map(\.index) == [1, 2, 3], "旧读取回来也不能把刚保存的账号擦掉")
        #expect(vm.overview?.pendingApply == true)

        #expect(await eventually { api.holdOverview.count == 1 })
        api.holdOverview.release()
        #expect(await eventually { vm.overview == after })
    }

    @Test("总览还没读到时保存的回调不会凭空造出一份总览")
    func savingBeforeAnythingIsLoadedDoesNotInventAnOverview() async {
        let api = ScriptedRewardsAPI()
        api.holdOverview.isOn = true
        let vm = make(api)
        vm.accountSaved(sampleAccount(3), created: true)
        #expect(vm.overview == nil)
        #expect(vm.load.isLoading)
        await finishReads(api)
    }

    // MARK: 保存定时之后

    @Test("定时保存之后：换成存下的计划，再读一次总览（回应不含容器自带 cron 的现状）")
    func aSavedScheduleReplacesTheOldOne() async {
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview(schedule: sampleSchedule(startHour: 7, endHour: 9, legacyCron: "0 7 * * *"))),
            .success(sampleOverview(schedule: sampleSchedule(startHour: 8, endHour: 12))),
        ])
        let vm = await loaded(api)
        api.holdOverview.isOn = true
        vm.scheduleSaved(sampleSchedule(startHour: 8, endHour: 12, legacyCron: "0 7 * * *"))
        #expect(vm.overview?.schedule?.startHour == 8)
        #expect(vm.overview?.schedule?.endHour == 12)
        #expect(vm.overview?.pendingApply == false, "定时不影响账号文件，不需要应用变更")

        #expect(await eventually { api.holdOverview.count == 1 })
        api.holdOverview.release()
        #expect(await eventually { vm.overview?.schedule?.legacyCron == "" })
    }

    // MARK: 删除

    @Test("删除成功：去掉这个账号，标出「待应用」，提示，再读一次真实状态")
    func deletingAnAccount() async {
        let toasts = ToastCenter()
        let server = sampleOverview(pendingApply: true, accounts: [sampleAccount(1)])
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: twoAccounts())), .success(server)])
        let vm = await loaded(api, toasts: toasts)
        await vm.remove(sampleAccount(2, email: "bob@example.test"))
        #expect(api.deleted == [2])
        #expect(vm.overview?.accounts.map(\.index) == [1])
        #expect(vm.overview?.pendingApply == true)
        #expect(toastMessages(toasts, .success) == ["已删除，点「应用变更」后生效"])
        #expect(vm.removing == nil)
        #expect(await eventually { api.overviewCalls == 2 && vm.overview == server })
    }

    @Test("删除失败：账号还在，不标「待应用」，弹服务器的原话，不去读总览")
    func aFailedDeleteChangesNothing() async {
        let toasts = ToastCenter()
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: twoAccounts()))])
        api.deleteFailure = ApiError(status: 404, message: "账号不存在")
        let vm = await loaded(api, toasts: toasts)
        await vm.remove(sampleAccount(2))
        #expect(vm.overview?.accounts.map(\.index) == [1, 2])
        #expect(vm.overview?.pendingApply == false)
        #expect(toastMessages(toasts, .error) == ["账号不存在"])
        #expect(toastMessages(toasts, .success).isEmpty)
        #expect(vm.removing == nil)
        for _ in 0..<5 { await Task.yield() }
        #expect(api.overviewCalls == 1, "删失败了没有改动，不必再读")
    }

    @Test("删除期间：记下正在删哪一个；这时再删别的只发一个请求")
    func onlyOneDeleteAtATime() async {
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview(accounts: twoAccounts())),
            .success(sampleOverview(pendingApply: true, accounts: [sampleAccount(1)])),
        ])
        api.holdDelete.isOn = true
        let vm = await loaded(api)
        let first = Task { await vm.remove(sampleAccount(2)) }
        #expect(await eventually { api.holdDelete.count == 1 })
        #expect(vm.removing == 2)
        await vm.remove(sampleAccount(1))
        #expect(api.deleted == [2], "第二次被挡下，没有发出去")
        api.holdDelete.release()
        await first.value
        #expect(vm.removing == nil)
        #expect(await eventually { vm.overview?.accounts.map(\.index) == [1] })
    }

    @Test("被门禁挡下（请先登录）：不弹提示，账号还在")
    func aGateRefusalWhileDeletingIsLeftToTheAuthFlow() async {
        let toasts = ToastCenter()
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: twoAccounts()))])
        api.deleteFailure = ApiError(status: 401, message: "请先登录")
        let vm = await loaded(api, toasts: toasts)
        await vm.remove(sampleAccount(2))
        #expect(toasts.toasts.isEmpty)
        #expect(vm.overview?.accounts.count == 2)
    }

    // MARK: 造表单

    @Test("账号表单：新增是空表单，编辑带着那个账号；保存成功后页面按「新增」或「修改」更新")
    func formsReportBackToThePage() async {
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(accounts: twoAccounts()))])
        let vm = await loaded(api)

        let add = vm.makeAccountForm(for: nil)
        #expect(!add.isEditing)
        add.email = "carol@example.test"
        api.holdOverview.isOn = true
        #expect(await add.submit())
        #expect(vm.overview?.accounts.map(\.index) == [1, 2, 3])

        let edit = vm.makeAccountForm(for: vm.overview?.accounts[0])
        #expect(edit.isEditing && edit.email == "user1@example.test")
        api.updateResult = .success(sampleAccount(1, email: "renamed@example.test"))
        await edit.loadSecrets()
        edit.email = "renamed@example.test"
        #expect(await edit.submit())
        #expect(vm.overview?.accounts.map(\.index) == [1, 2, 3], "修改不增加账号")
        #expect(vm.overview?.accounts[0].email == "renamed@example.test")
        await finishReads(api, count: 2)
    }

    @Test("定时表单：总览里有计划才给，带着现在的计划；保存成功后页面换成存下的")
    func scheduleEditorReportsBackToThePage() async throws {
        let api = ScriptedRewardsAPI(overviews: [
            .success(sampleOverview(schedule: sampleSchedule(startHour: 7, endHour: 9)))
        ])
        let vm = await loaded(api)
        let editor = try #require(vm.makeScheduleEditor())
        #expect(editor.startHour == 7 && editor.endHour == 9)
        editor.startHour = 10
        editor.endHour = 11
        api.scheduleResult = .success(sampleSchedule(startHour: 10, endHour: 11))
        api.holdOverview.isOn = true
        #expect(await editor.submit())
        #expect(vm.overview?.schedule?.startHour == 10)
        await finishReads(api)
    }

    @Test("没有计划（总览里 schedule 为空）或总览还没读到：不给定时表单")
    func noScheduleNoEditor() async {
        let vm = make(ScriptedRewardsAPI())
        #expect(vm.makeScheduleEditor() == nil, "还没读到")
        let api = ScriptedRewardsAPI(overviews: [.success(sampleOverview(schedule: nil))])
        let loadedVM = await loaded(api)
        #expect(loadedVM.makeScheduleEditor() == nil)
    }
}
