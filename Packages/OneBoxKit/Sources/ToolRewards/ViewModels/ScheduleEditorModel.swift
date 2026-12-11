import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// ScheduleEditorModel 是「定时运行」弹层背后的状态，规则对应 Web 的 `ScheduleEditor.vue`：
/// 开启时选北京时间的开始与结束整点，关闭时只告诉服务器「关」，它会保留上次存的时间段。
@MainActor @Observable
public final class ScheduleEditorModel: Identifiable {
    /// 开始 0 到 23、结束 1 到 24（24 点是午夜）：时间段不跨午夜，所以只有「开始早于结束」这一条要校验。
    public static let startOptions = RewardsSchedule.hourOptions(from: 0, to: 23)
    public static let endOptions = RewardsSchedule.hourOptions(from: 1, to: 24)

    /// Place 是弹层里出错时要让人看到的地方。
    enum Place: Hashable, Sendable { case range, failure }

    /// 与 `Identifiable` 配合，让 `.sheet(item:)` 每次新开都是一个新的弹层。
    public nonisolated let id = UUID()

    public var isOn: Bool
    public var startHour: Int
    public var endHour: Int

    public private(set) var rangeError: String?
    public private(set) var failure: String?
    public private(set) var isSaving = false
    /// attention 在每次出错时换成新值，界面据此滚到出错的地方，见 `Beacon`。
    private(set) var attention: Beacon<Place>?

    private let api: any RewardsAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor (Schedule) -> Void
    private var beacons = 0

    public init(
        schedule: Schedule, api: any RewardsAPI, toasts: ToastCenter,
        onSaved: @escaping @MainActor (_ saved: Schedule) -> Void
    ) {
        isOn = schedule.enabled
        startHour = schedule.startHour
        endHour = schedule.endHour
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
    }

    /// submit 保存，成功返回 true（调用方据此关掉弹层）。同一刻只发一个请求；失败写在弹层里，选的时间原样留着。
    @discardableResult
    public func submit() async -> Bool {
        guard !isSaving else { return false }
        rangeError = nil
        failure = nil
        if isOn, startHour >= endHour {
            rangeError = RewardsMessages.rangeInvalid
            point(at: .range)
            return false
        }
        isSaving = true
        defer { isSaving = false }
        let saved: Schedule
        do {
            saved = try await api.saveSchedule(isOn ? .on(start: startHour, end: endHour) : .off)
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            failure = describeError(error)
            point(at: .failure)
            return false
        }
        toasts.success(RewardsMessages.scheduleSaved)
        onSaved(saved)
        return true
    }
}

extension ScheduleEditorModel {
    private func point(at place: Place) {
        beacons += 1
        attention = Beacon(place: place, serial: beacons)
    }
}
