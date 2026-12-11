import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 定时运行的表单，逐条对应 Web 的 `ScheduleEditor.test.ts`：开始早于结束才能开启，关闭时只告诉服务器「关」。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ScheduleEditorModelTests {
    final class Saved {
        var schedules: [Schedule] = []
    }

    private func make(
        _ api: ScriptedRewardsAPI = ScriptedRewardsAPI(), schedule: Schedule = sampleSchedule(startHour: 7, endHour: 9),
        toasts: ToastCenter = ToastCenter(), saved: Saved = Saved()
    ) -> ScheduleEditorModel {
        ScheduleEditorModel(schedule: schedule, api: api, toasts: toasts) { saved.schedules.append($0) }
    }

    @Test("起始内容照现有的计划：开关、开始与结束的整点")
    func startsFromTheSchedule() {
        let on = make(schedule: sampleSchedule(enabled: true, startHour: 8, endHour: 12))
        #expect(on.isOn && on.startHour == 8 && on.endHour == 12)
        let off = make(schedule: sampleSchedule(enabled: false, startHour: 6, endHour: 7))
        #expect(!off.isOn && off.startHour == 6 && off.endHour == 7, "关着时也要带出上次存的时间段")
    }

    @Test("开始可选 0 到 23 点，结束可选 1 到 24 点（24 点是午夜），写成「7 点」")
    func hourOptions() {
        let starts = ScheduleEditorModel.startOptions
        #expect(starts.map(\.value) == Array(0...23))
        #expect(starts[7].label == "7 点")
        let ends = ScheduleEditorModel.endOptions
        #expect(ends.map(\.value) == Array(1...24))
        #expect(ends.last?.label == "24 点")
    }

    @Test("开启：送开始与结束的整点，成功后提示、把存下的计划交给页面")
    func savesAnEnabledSchedule() async {
        let api = ScriptedRewardsAPI()
        api.scheduleResult = .success(sampleSchedule(startHour: 8, endHour: 12))
        let toasts = ToastCenter()
        let saved = Saved()
        let editor = make(api, toasts: toasts, saved: saved)
        editor.startHour = 8
        editor.endHour = 12
        #expect(await editor.submit())
        #expect(api.savedSchedules == [.on(start: 8, end: 12)])
        #expect(toastMessages(toasts, .success) == ["已保存计划"])
        #expect(saved.schedules == [sampleSchedule(startHour: 8, endHour: 12)])
        #expect(!editor.isSaving)
    }

    @Test("开始不早于结束就不能开启：错误写在结束下面，什么都不发；改对之后再提交，错误消失")
    func startMustBeBeforeEnd() async {
        let api = ScriptedRewardsAPI()
        let editor = make(api)
        for (start, end) in [(9, 9), (10, 9), (23, 1)] {
            editor.startHour = start
            editor.endHour = end
            #expect(await editor.submit() == false, "\(start) 点到 \(end) 点")
            #expect(editor.rangeError == "结束时间要晚于开始时间")
        }
        #expect(api.savedSchedules.isEmpty)

        editor.startHour = 23
        editor.endHour = 24
        #expect(await editor.submit(), "23 点到 24 点（午夜）合法")
        #expect(editor.rangeError == nil)
        #expect(api.savedSchedules == [.on(start: 23, end: 24)])
    }

    @Test("关闭：时间段不合格也不拦，只送 {enabled:false}，服务器保留上次的时间段")
    func turningOffSkipsTheRangeCheck() async {
        let api = ScriptedRewardsAPI()
        let editor = make(api)
        editor.isOn = false
        editor.startHour = 12
        editor.endHour = 3
        #expect(await editor.submit())
        #expect(api.savedSchedules == [.off])
        #expect(editor.rangeError == nil)
    }

    @Test("服务器拒绝：原话写在弹层里，不弹提示，选的时间原样留着")
    func rejectionIsWrittenInTheSheet() async {
        let api = ScriptedRewardsAPI()
        api.scheduleResult = .failure(ApiError(status: 502, message: "连不上 Rewards 服务"))
        let toasts = ToastCenter()
        let saved = Saved()
        let editor = make(api, toasts: toasts, saved: saved)
        editor.startHour = 5
        editor.endHour = 6
        #expect(await editor.submit() == false)
        #expect(editor.failure == "连不上 Rewards 服务")
        #expect(editor.startHour == 5 && editor.endHour == 6)
        #expect(toasts.toasts.isEmpty)
        #expect(saved.schedules.isEmpty)
        #expect(!editor.isSaving)

        api.scheduleResult = .success(sampleSchedule())
        #expect(await editor.submit())
        #expect(editor.failure == nil)
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，弹层里不写这句话")
    func aGateRefusalIsLeftToTheAuthFlow() async {
        let api = ScriptedRewardsAPI()
        api.scheduleResult = .failure(ApiError(status: 401, message: "请先登录"))
        let editor = make(api)
        #expect(await editor.submit() == false)
        #expect(editor.failure == nil)
    }

    @Test("请求被取消：不写失败，也不交给页面")
    func cancellationIsSilent() async {
        let api = ScriptedRewardsAPI()
        api.cancelsWrites = true
        let saved = Saved()
        let editor = make(api, saved: saved)
        #expect(await editor.submit() == false)
        #expect(editor.failure == nil)
        #expect(saved.schedules.isEmpty)
        #expect(!editor.isSaving)
    }

    @Test("出错时指给界面看：时间段不对指向「结束」，服务器拒绝指向失败说明；同样的错误再来一次是新的信号；成功不指")
    func errorsPointTheUserAtThePlace() async {
        let api = ScriptedRewardsAPI()
        let editor = make(api)
        #expect(editor.attention == nil)

        editor.startHour = 10
        editor.endHour = 9
        #expect(await editor.submit() == false)
        #expect(editor.attention?.place == .range)
        let first = editor.attention
        #expect(await editor.submit() == false)
        #expect(editor.attention != first)

        editor.endHour = 11
        api.scheduleResult = .failure(ApiError(status: 502, message: "连不上 Rewards 服务"))
        #expect(await editor.submit() == false)
        #expect(editor.attention?.place == .failure)

        api.scheduleResult = .success(sampleSchedule())
        let before = editor.attention
        #expect(await editor.submit())
        #expect(editor.attention == before)
    }

    @Test("被门禁挡下或被取消不指")
    func silentFailuresPointNowhere() async {
        let api = ScriptedRewardsAPI()
        api.scheduleResult = .failure(ApiError(status: 401, message: "请先登录"))
        let editor = make(api)
        #expect(await editor.submit() == false)
        api.cancelsWrites = true
        #expect(await editor.submit() == false)
        #expect(editor.attention == nil)
    }

    @Test("保存期间再点保存：只发一个请求")
    func doubleSubmitSendsOne() async {
        let api = ScriptedRewardsAPI()
        api.holdSchedule.isOn = true
        let editor = make(api)
        let first = Task { await editor.submit() }
        #expect(await eventually { api.holdSchedule.count == 1 })
        #expect(editor.isSaving)
        #expect(await editor.submit() == false)
        api.holdSchedule.release()
        #expect(await first.value)
        #expect(api.savedSchedules.count == 1)
    }
}
