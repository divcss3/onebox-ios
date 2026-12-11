import Foundation
import Observation
import OneBoxCore

/// BalanceModel 管一个服务商的账户余额：向服务器现查，查不到由它自己写出原因。行为对齐 Web 的 `GroupBalance.vue`。
@MainActor @Observable
public final class BalanceModel {
    public let groupID: String
    /// title 是服务商的名字，给刷新按钮起读屏用的名字。
    public let title: String
    /// view 是最近一次查到的回答；本服务器答不上来时清掉：摆着上一次的余额，比什么都不摆更容易让人误会。
    public private(set) var view: BalancePayload?
    /// failure 是我们自己的服务器没答上来（断网、500）；服务商那头的失败在 `view.state` 里。
    public private(set) var failure: String?
    /// isLoading 为真时有一次查询在路上；重查时旧数字留在屏幕上。
    public private(set) var isLoading = false

    private let api: any SystemAPI
    /// gate 让每次查询领一张票：换了 Key 时旧的查询可能还没回来，晚到的旧答案不能盖掉新的。
    private let gate = LatestGate()

    public init(groupID: String, title: String, api: any SystemAPI) {
        self.groupID = groupID
        self.title = title
        self.api = api
    }

    /// load 查一次；换了 Key 时也走这里，会让还在路上的旧查询作废。
    public func load() async {
        let ticket = gate.begin()
        isLoading = true
        do {
            let payload = try await api.balance(group: groupID)
            guard gate.isCurrent(ticket) else { return }
            view = payload
            failure = nil
        } catch is CancellationError {
            // 被取消的这次不是失败；留着 `isLoading` 交给取代它的那一次（如果有）去结束。
            if gate.isCurrent(ticket) { isLoading = false }
            return
        } catch {
            guard gate.isCurrent(ticket) else { return }
            view = nil
            failure = describeError(error)
        }
        isLoading = false
    }

    /// refresh 是用户点了刷新：已经有一次在路上就不叠第二次。
    public func refresh() async {
        guard !isLoading else { return }
        await load()
    }
}

/// GroupTestModel 管一个设置组的「发送测试」：用保存好的设置真做一次，让管理员当场知道配对了没有。行为对齐 Web 的 `GroupTest.vue`。
@MainActor @Observable
public final class GroupTestModel {
    public let groupID: String
    /// view 是最近一次的结果；没发成就清掉：摆着上一次的「已发送」，比什么都不摆更容易让人误会。
    public private(set) var view: TestPayload?
    /// failure 是我们自己的服务器没答上来；真发的那一步没成功，是 `view.state` 里的 failed。
    public private(set) var failure: String?
    public private(set) var isSending = false

    private let api: any SystemAPI

    public init(groupID: String, api: any SystemAPI) {
        self.groupID = groupID
        self.api = api
    }

    public func send() async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        do {
            view = try await api.test(group: groupID)
            failure = nil
        } catch is CancellationError {
            return
        } catch {
            view = nil
            failure = describeError(error)
        }
    }
}
