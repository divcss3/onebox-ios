import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// SystemViewModel 管「系统管理」里的设置：读全部设置组，并在任何一项保存之后把整份设置换成服务器回的新状态。
/// 行为对齐 Web 的 `SystemView.vue`；每一组、每一项各自的状态在它们自己的模型里（`SettingGroupModel`、`SettingFieldModel`）。
@MainActor @Observable
public final class SystemViewModel {
    /// state 是设置的读取状态：读不到时写原因、带重试；读到了是各组的模型。
    public private(set) var state: LoadState<[SettingGroupModel]> = .loading

    private let api: any SystemAPI
    private let toasts: ToastCenter
    @ObservationIgnored private var hasLoaded = false

    public init(context: ToolContext, api: (any SystemAPI)? = nil) {
        self.api = api ?? LiveSystemAPI(client: context.api)
        toasts = context.toasts
    }

    /// groups 是读到的各组，顺序就是服务器给的顺序；还没读到是空。
    public var groups: [SettingGroupModel] { state.value ?? [] }

    /// group 按 id 找一组；服务器不再给这一组（换了版本）时是 nil。
    public func group(id: String) -> SettingGroupModel? {
        groups.first { $0.id == id }
    }

    /// loadIfNeeded 在页面第一次出现时读设置；退回根页面再出现不会重读，没保存的输入才不会被冲掉。
    public func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await load()
    }

    /// load 读全部设置。读取是静默的：失败写在页面里，带「重试」。
    public func load() async {
        state.restart()
        do {
            state = .loaded(merge(try await api.settings()))
        } catch is CancellationError {
            // 被取消的读取不算读过：下一次出现时再读，不让页面停在「正在加载」。
            hasLoaded = false
            return
        } catch {
            state.finish(.failure(error))
        }
    }

    /// replace 把整份设置换成服务器回的新状态：保存一项之后调。
    /// 每个设置项按键复用自己的模型，所以别的框里还没保存的字不受影响。
    func replace(_ payload: SettingsPayload) {
        state = .loaded(merge(payload))
    }

    /// merge 让每一组沿用已有的模型（按 id），没有的才新建；服务器不再给的组随之丢掉。
    private func merge(_ payload: SettingsPayload) -> [SettingGroupModel] {
        let existing = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return payload.groups.map { next in
            if let model = existing[next.id] {
                model.adopt(next)
                return model
            }
            return SettingGroupModel(
                group: next, api: api, toasts: toasts,
                onUpdated: { [weak self] payload in self?.replace(payload) })
        }
    }
}
