import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolV2ex

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exTopicViewModelTests {
    private func make(_ api: ScriptedV2exAPI) -> V2exTopicViewModel {
        V2exTopicViewModel(topicID: 1001, context: v2exContext(), api: api)
    }

    @Test("第一次读主题不带 refresh；读到后记下整篇")
    func firstLoad() async {
        let api = ScriptedV2exAPI()
        api.topicHandler = { id, _ in sampleTopicDetail(id: id, title: "主题标题") }
        let vm = make(api)
        #expect(vm.state.isLoading)
        await vm.load()
        #expect(vm.topic?.id == 1001)
        #expect(vm.topic?.title == "主题标题")
        #expect(api.topicCalls.count == 1)
        #expect(api.topicCalls.first?.id == 1001)
        #expect(api.topicCalls.first?.refresh == false)
        #expect(!vm.refreshFailed)
    }

    @Test("第一次失败写服务器原话；重试带 refresh=1，先回到加载中")
    func failureThenRetry() async {
        let api = ScriptedV2exAPI()
        api.topicHandler = { _, _ in throw ApiError(status: 502, message: "读取 V2EX 帖子失败，请稍后重试") }
        let vm = make(api)
        await vm.load()
        #expect(vm.state.failureMessage == "读取 V2EX 帖子失败，请稍后重试")
        #expect(vm.topic == nil)

        let hold = Hold()
        hold.isOn = true
        api.topicHandler = { id, _ in
            await hold.wait()
            return sampleTopicDetail(id: id, title: "重试成功")
        }
        let retrying = Task { await vm.retry() }
        #expect(await eventually { hold.count == 1 })
        #expect(vm.state.isLoading)
        hold.release()
        await retrying.value
        #expect(vm.topic?.title == "重试成功")
        #expect(api.topicCalls.last?.refresh == true)
    }

    @Test("已有主题时刷新失败：旧内容留着并标为过期，下次读到恢复")
    func refreshFailureKeepsOldTopic() async {
        let api = ScriptedV2exAPI()
        api.topicHandler = { id, _ in sampleTopicDetail(id: id, title: "旧标题") }
        let vm = make(api)
        await vm.load()
        api.topicHandler = { _, _ in throw v2exNetworkDown }
        await vm.refresh()
        #expect(vm.topic?.title == "旧标题")
        #expect(vm.refreshFailed)
        #expect(vm.state.failureMessage == nil)
        #expect(api.topicCalls.last?.refresh == true)

        api.topicHandler = { id, _ in sampleTopicDetail(id: id, title: "新标题") }
        await vm.refresh()
        #expect(vm.topic?.title == "新标题")
        #expect(!vm.refreshFailed)
    }

    @Test("取消不算失败")
    func cancellationIsNotFailure() async {
        let api = ScriptedV2exAPI()
        api.topicHandler = { id, _ in sampleTopicDetail(id: id, title: "旧标题") }
        let vm = make(api)
        await vm.load()
        api.topicHandler = { _, _ in throw CancellationError() }
        await vm.refresh()
        #expect(vm.topic?.title == "旧标题")
        #expect(!vm.refreshFailed)
    }

    @Test("刷新在途时发的更晚一次结果先回来：更早那次晚到不能盖掉新的")
    func newerResponseWins() async {
        let api = ScriptedV2exAPI()
        let firstHold = Hold()
        firstHold.isOn = true
        let calls = TestBox(0)
        api.topicHandler = { id, _ in
            calls.value += 1
            if calls.value == 1 {
                await firstHold.wait()
                return sampleTopicDetail(id: id, title: "第一次")
            }
            return sampleTopicDetail(id: id, title: "第二次")
        }
        let vm = make(api)
        let first = Task { await vm.load() }
        #expect(await eventually { calls.value == 1 })
        await vm.refresh()
        #expect(vm.topic?.title == "第二次")
        firstHold.release()
        await first.value
        #expect(vm.topic?.title == "第二次")
        #expect(!vm.refreshFailed)
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct V2exCheckinModelTests {
    private func make(_ api: ScriptedV2exAPI, toasts: ToastCenter = ToastCenter()) -> V2exCheckinModel {
        V2exCheckinModel(context: v2exContext(toasts: toasts), api: api)
    }

    @Test("签到状态的几种说法与 Web 一致")
    func summaryAndCanCheckin() async {
        let api = ScriptedV2exAPI()
        let model = make(api)
        #expect(model.summary == "")
        #expect(!model.canCheckin)

        api.checkinStatusHandler = { sampleCheckin() }
        await model.load()
        #expect(model.summary == "今日未签到")
        #expect(model.canCheckin)
        #expect(model.status?.configured == true)

        api.checkinStatusHandler = { sampleCheckin(configured: false, state: .unconfigured, message: "还没有配置") }
        await model.load()
        #expect(model.summary == "还没有配置")
        #expect(!model.canCheckin)

        api.checkinStatusHandler = {
            sampleCheckin(
                checkedInToday: false, state: .failed, message: "A2 Cookie 已失效")
        }
        await model.load()
        #expect(model.summary == "签到失败")
        #expect(model.canCheckin)

        api.checkinStatusHandler = {
            sampleCheckin(checkedInToday: true, state: .success, message: "")
        }
        await model.load()
        #expect(model.summary == "今日已签到")
        #expect(!model.canCheckin)

        api.checkinStatusHandler = {
            sampleCheckin(checkedInToday: true, state: .success, message: "今日已签到，已连续登录 3 天")
        }
        await model.load()
        #expect(model.summary == "今日已签到，已连续登录 3 天")
    }

    @Test("读签到状态失败或取消不影响页面，也不清掉已经读到的状态")
    func loadFailureIsIgnored() async {
        let api = ScriptedV2exAPI()
        let model = make(api)
        api.checkinStatusHandler = { throw v2exNetworkDown }
        await model.load()
        #expect(model.status == nil)

        api.checkinStatusHandler = { sampleCheckin() }
        await model.load()
        #expect(model.status == sampleCheckin())

        api.checkinStatusHandler = { throw v2exNetworkDown }
        await model.load()
        #expect(model.status == sampleCheckin())
        #expect(model.summary == "今日未签到")
    }

    @Test("手动签到成功：更新状态并弹成功提示；已签、失败、未配置与普通信息各按 Web 规则弹提示")
    func manualCheckinToasts() async {
        let api = ScriptedV2exAPI()
        let toasts = ToastCenter()
        let model = make(api, toasts: toasts)
        let done = sampleCheckin(
            checkedInToday: true, state: .success, message: "今日已签到，已连续登录 3 天", streakDays: 3)
        api.checkinHandler = { done }
        await model.manualCheckin()
        #expect(model.status == done)
        #expect(v2exToastMessages(toasts, .success) == ["今日已签到，已连续登录 3 天"])
        #expect(!model.busy)

        api.checkinHandler = {
            sampleCheckin(configured: false, state: .unconfigured, message: "还没有配置")
        }
        await model.manualCheckin()
        #expect(v2exToastMessages(toasts, .error) == ["还没有配置"])

        api.checkinHandler = { sampleCheckin(state: .failed, message: "签到失败原因") }
        await model.manualCheckin()
        #expect(v2exToastMessages(toasts, .error) == ["还没有配置", "签到失败原因"])

        api.checkinHandler = { sampleCheckin(state: .already, message: "今日已签到") }
        await model.manualCheckin()
        #expect(v2exToastMessages(toasts, .info) == ["今日已签到"])

        api.checkinHandler = { sampleCheckin(state: .idle, message: "稍后再试") }
        await model.manualCheckin()
        #expect(v2exToastMessages(toasts, .info) == ["今日已签到", "稍后再试"])
    }

    @Test("手动签到请求失败弹服务器的原话，状态与忙碌标记复位；连点只发一个请求")
    func manualCheckinFailureAndSingleFlight() async {
        let api = ScriptedV2exAPI()
        let toasts = ToastCenter()
        let model = make(api, toasts: toasts)
        api.checkinHandler = { throw ApiError(status: 500, message: "服务器内部错误") }
        await model.manualCheckin()
        #expect(v2exToastMessages(toasts, .error) == ["服务器内部错误"])
        #expect(!model.busy)
        #expect(model.status == nil)

        let hold = Hold()
        hold.isOn = true
        api.checkinHandler = {
            await hold.wait()
            return sampleCheckin(
                checkedInToday: true, state: .success, message: "今日已签到")
        }
        let first = Task { await model.manualCheckin() }
        #expect(await eventually { model.busy && hold.count == 1 })
        await model.manualCheckin()
        #expect(api.checkinCalls == 2, "第二次还在进行中被挡下")
        hold.release()
        await first.value
        #expect(model.status?.checkedInToday == true)
        #expect(!model.busy)
    }

    @Test("手动签到之前发出的状态读取晚到，不能盖掉刚签到的结果")
    func lateStatusLoadDoesNotOverwriteManualCheckin() async {
        let api = ScriptedV2exAPI()
        let model = make(api)
        let statusHold = Hold()
        statusHold.isOn = true
        api.checkinStatusHandler = {
            await statusHold.wait()
            return sampleCheckin()
        }
        let loading = Task { await model.load() }
        #expect(await eventually { statusHold.count == 1 })
        let done = sampleCheckin(checkedInToday: true, state: .success, message: "今日已签到")
        api.checkinHandler = { done }
        await model.manualCheckin()
        #expect(model.status == done)
        statusHold.release()
        await loading.value
        #expect(model.status == done)
    }
}
