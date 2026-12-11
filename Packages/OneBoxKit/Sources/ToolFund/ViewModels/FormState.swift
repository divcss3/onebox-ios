import Foundation
import Observation
import OneBoxCore

/// FormState 是基金各个表单弹层共有的提交状态：同一刻只发一个请求、失败写在弹层里、出错时给界面一个滚动的信号。
/// 失败不弹提示（`ToastCenter` 盖在最外层，弹层会把它挡住），用户填的内容原样留着，改一改就能再提交。
@MainActor @Observable
final class FormState {
    private(set) var isSaving = false
    private(set) var failure: String?
    /// attention 在每次出错时换成新值，界面据此滚到出错的地方，见 `Beacon`。
    private(set) var attention: Beacon<FundFormPlace>?

    @ObservationIgnored private var beacons = 0

    /// point 让界面滚到某个位置。
    func point(at place: FundFormPlace) {
        beacons += 1
        attention = Beacon(place: place, serial: beacons)
    }

    /// run 提交一次：成功返回 true。取消不是失败；被门禁挡下（`请先登录`）也不写在这里，认证流程会接手。
    func run(_ work: () async throws -> Void) async -> Bool {
        guard !isSaving else { return false }
        failure = nil
        isSaving = true
        defer { isSaving = false }
        do {
            try await work()
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            failure = describeError(error)
            point(at: .failure)
            return false
        }
        return true
    }
}

/// FundSubmittable 是五个表单模型共有的两样东西：提交状态与提交动作，`FundFormShell` 只靠它们画外壳。
@MainActor
protocol FundSubmittable: AnyObject {
    var form: FormState { get }
    func submit() async -> Bool
}

extension AddFundFormModel: FundSubmittable {}
extension CalibrateFormModel: FundSubmittable {}
extension DcaFormModel: FundSubmittable {}
extension RenameFormModel: FundSubmittable {}
extension TradeFormModel: FundSubmittable {}
