import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// MembersViewModel 管「成员」页：读成员名单、删除成员，并给添加与改授权的对话框造它们的模型。行为对齐 Web 的 `MembersPanel.vue`。
/// 每次修改（添加、改授权、删除）服务器都回整份名单，页面以它为准，不再自己拼。
@MainActor @Observable
public final class MembersViewModel {
    /// Phase 是名单所处的阶段。`upstream` 不是故障：开发机的身份交给上游核实，名单也在上游，这里只说去哪里管。
    public enum Phase: Sendable, Equatable {
        case loading
        case ready(MembersPayload)
        case failed(String)
        case upstream(String)
    }

    public private(set) var phase: Phase = .loading
    /// removingID 是正在删的那个成员；同一刻至多一个。
    public private(set) var removingID: Int?

    private let context: ToolContext
    private let api: any SystemAPI
    /// gate 让每次读取领一张票，修改带回新名单时让在途的读取作废：晚到的旧名单不能盖掉刚刚改好的。
    private let gate = LatestGate()
    @ObservationIgnored private var hasLoaded = false

    public init(context: ToolContext, api: (any SystemAPI)? = nil) {
        self.context = context
        self.api = api ?? LiveSystemAPI(client: context.api)
    }

    /// payload 是读到的名单；还没读到、读失败或名单在上游时是 nil。
    public var payload: MembersPayload? {
        if case .ready(let payload) = phase { payload } else { nil }
    }

    /// assignable 是授权清单，见 `MembersPresentation.assignable`。
    public var assignable: [AssignableApp] {
        MembersPresentation.assignable(serverApps: payload?.apps ?? [], tools: context.tools)
    }

    public func summary(of member: Member) -> String {
        MembersPresentation.summary(of: member, tools: context.tools)
    }

    /// loadIfNeeded 在页面第一次出现时读名单；退回再进来不重读。
    public func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await load()
    }

    /// load 读名单。读取是静默的：失败写在页面里、带「重试」；已经有名单时读失败就留着旧的，不把能用的页面换成一条错误。
    public func load() async {
        let ticket = gate.begin()
        if case .failed = phase { phase = .loading }
        do {
            let next = try await api.members()
            guard gate.isCurrent(ticket) else { return }
            phase = .ready(next)
        } catch is CancellationError {
            // 被取消的读取不算读过：下一次出现时再读，不让页面停在「正在加载」。
            hasLoaded = false
        } catch {
            guard gate.isCurrent(ticket) else { return }
            let message = describeError(error)
            if let error = error as? ApiError, error.status == 409 {
                phase = .upstream(message)
            } else if payload == nil {
                phase = .failed(message)
            }
        }
    }

    /// replace 换上服务器回的新名单，并让在途的读取作废。
    func replace(_ next: MembersPayload) {
        gate.invalidate()
        phase = .ready(next)
    }

    /// remove 删除一个成员：确认是页面上的事，到这里就是要删了。成功换上新名单并提示「已删除」；
    /// 失败弹服务器的原话，这一行留在原处，可以再删一次。
    public func remove(_ member: Member) async {
        guard removingID == nil else { return }
        removingID = member.id
        defer { removingID = nil }
        guard let next = await context.perform({ try await api.removeMember(id: member.id) }) else { return }
        replace(next)
        context.toasts.success(SystemMessages.removed)
    }

    /// makeEditor 给「添加成员」（`member` 为空）或某个成员的「授权」造对话框的模型；保存成功后名单换成服务器回的。
    public func makeEditor(for member: Member?) -> MemberEditorModel {
        MemberEditorModel(
            member: member, apps: assignable, api: api, toasts: context.toasts,
            onSaved: { [weak self] next in self?.replace(next) })
    }
}
