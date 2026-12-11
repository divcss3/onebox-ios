import Observation
import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ShellModel 是外壳的状态与规则：标签栏里是哪几个应用、选中的是哪一项、「更多」里推入了哪个应用、有没有等着用户确认的离开。
/// 不画任何视图（只借 SwiftUI 的 `NavigationPath` 装「更多」栈的路径），所以能脱离界面单测；
/// 外壳只依赖应用的元数据与身份，不认识任何一个具体的应用。
@MainActor
@Observable
public final class ShellModel {
    /// PendingLeave 是被「还有没做完的内容」拦下、等用户确认的动作。
    public enum PendingLeave: Equatable, Sendable {
        /// closeTool 是退出「更多」里正开着的那个应用。
        case closeTool
        case logout
    }

    public let identity: Identity
    public let tools: [ToolDescriptor]
    public let layout: ShellLayout
    public let leaveGuard: LeaveGuard
    /// tabTools 是标签栏里的应用，按标签的顺序；登录期间不变。
    public let tabTools: [ToolDescriptor]
    /// selection 是选中的标签；界面把它绑给 `TabView`。
    public var selection: ShellTab
    /// moreRoutes 是「更多」里推入的应用：目前最多一个（应用页里再往下推是应用自己的事）。
    public private(set) var moreRoutes: [MoreRoute] = []
    /// morePath 是「更多」导航栈的路径：第一项是推入的应用（`MoreRoute`），其后是应用自己往下压的页面，所以要用能装任何类型的 `NavigationPath`。
    /// 改它只在点击与按钮的动作里做：在视图更新的回调里改，导航栈不理（实测，`onChange`、`task(id:)` 都不行）。
    public private(set) var morePath = NavigationPath()
    public private(set) var pendingLeave: PendingLeave?
    public private(set) var isLoggingOut = false

    @ObservationIgnored private let logoutAction: @MainActor () async -> Void

    /// init 的 `openToolID` 是启动参数指定的应用（只有调试与界面测试用）：他用得了就直接进它——在标签栏里就选中它的标签，
    /// 在「更多」里就选中「更多」并推入；否则按登录后的落点走（`Identity.entry`），落点不在标签栏里就停在第一个标签。
    /// `logout` 是真正去退出登录的动作（告诉服务器、清本机的会话）。
    public init(
        identity: Identity, tools: [ToolDescriptor], layout: ShellLayout, openToolID: String? = nil,
        leaveGuard: LeaveGuard = LeaveGuard(), logout: @escaping @MainActor () async -> Void
    ) {
        self.identity = identity
        self.tools = tools
        self.layout = layout
        self.leaveGuard = leaveGuard
        logoutAction = logout
        let usable = tools.filter { Self.isUsable($0, by: identity) }
        let tabTools = layout.tabTools(from: usable)
        let isTab = { (id: String) in tabTools.contains { $0.meta.id == id } }
        self.tabTools = tabTools
        if let openToolID, usable.contains(where: { $0.meta.id == openToolID }) {
            if isTab(openToolID) {
                selection = .tool(openToolID)
            } else {
                selection = .more
                applyMoreRoutes([MoreRoute(toolID: openToolID)])
            }
        } else if let entry = identity.entry(in: tools.map(\.meta))?.id, isTab(entry) {
            selection = .tool(entry)
        } else {
            selection = tabTools.first.map { .tool($0.meta.id) } ?? .more
        }
    }

    // MARK: 读

    /// usableTools 是登录的人用得了的私有应用，按注册表的顺序。
    public var usableTools: [ToolDescriptor] {
        tools.filter { Self.isUsable($0, by: identity) }
    }

    /// moreTools 是用得了、却不在标签栏里的应用，按注册表的顺序：「更多」里的列表就是它。
    public var moreTools: [ToolDescriptor] {
        usableTools.filter { tool in !tabTools.contains { $0.meta.id == tool.meta.id } }
    }

    /// showsLogout 表示「更多」里有没有退出登录：内网身份与上游核实的身份没有会话，没有退出可言。
    public var showsLogout: Bool { identity.canLogout }

    /// toolContext 造交给应用根视图的上下文：外壳自己的离开登记与提示中心，加上全部已注册应用的元数据。
    public func toolContext(
        api: APIClient, server: ServerInfo, toasts: ToastCenter, images: RemoteImageCache
    ) -> ToolContext {
        ToolContext(
            api: api, identity: identity, server: server, tools: tools.map(\.meta), toasts: toasts,
            leaveGuard: leaveGuard, images: images)
    }

    // MARK: 「更多」里的应用

    /// openMoreTool 推入「更多」里的一个应用。
    public func openMoreTool(_ toolID: String) {
        setMoreRoutes([MoreRoute(toolID: toolID)])
    }

    /// setMorePath 是导航栈要改路径时走的口子（系统的返回键、侧滑、应用自己往下压页面都会走到这里）：
    /// 弹空了就是退出应用，交给 `setMoreRoutes` 判断拦不拦；否则只是应用里的页面在变，照收。
    public func setMorePath(_ path: NavigationPath) {
        if path.isEmpty {
            setMoreRoutes([])
        } else {
            morePath = path
        }
    }

    /// setMoreRoutes 是「更多」里推入的应用要变时走的口子（自绘的返回键、「更多」标签的重复点按、路径被弹空都会走到这里）：
    /// 变少就是退出应用，有没做完的内容时不照办，记成待确认；退出之后上一个应用留下的登记清掉，不带到下一个。
    public func setMoreRoutes(_ routes: [MoreRoute]) {
        guard routes != moreRoutes else { return }
        if routes.count < moreRoutes.count {
            guard !leaveGuard.isDirty else {
                pendingLeave = .closeTool
                return
            }
            leaveGuard.reset()
        }
        applyMoreRoutes(routes)
    }

    /// requestCloseTool 是自绘返回键的动作：退出「更多」里正开着的应用，有没做完的内容时先记成待确认。
    public func requestCloseTool() {
        setMoreRoutes(Array(moreRoutes.dropLast()))
    }

    // MARK: 退出与确认

    /// requestLogout 请求退出登录：有没做完的内容时先记成待确认，否则直接退；已经在退了就忽略。
    public func requestLogout() async {
        guard !isLoggingOut else { return }
        guard !leaveGuard.isDirty else {
            pendingLeave = .logout
            return
        }
        await performLogout()
    }

    /// confirmLeave 是确认框里的「离开」：做那件被拦下的事。
    public func confirmLeave() async {
        guard let pending = pendingLeave else { return }
        pendingLeave = nil
        leaveGuard.reset()
        switch pending {
        case .closeTool: applyMoreRoutes(Array(moreRoutes.dropLast()))
        case .logout: await performLogout()
        }
    }

    /// cancelLeave 是确认框里的「继续编辑」：留在原地，没做完的内容还在。
    public func cancelLeave() {
        pendingLeave = nil
    }

    // MARK: 内部

    /// applyMoreRoutes 同时改推入的应用与栈的路径：路径整个换成只有这个应用的（应用里往下压的页面随之丢掉）。
    private func applyMoreRoutes(_ routes: [MoreRoute]) {
        moreRoutes = routes
        morePath = NavigationPath(routes)
    }

    private static func isUsable(_ tool: ToolDescriptor, by identity: Identity) -> Bool {
        tool.meta.requiresAuth && identity.canUse(tool.meta.id, superOnly: tool.meta.superOnly)
    }

    private func performLogout() async {
        isLoggingOut = true
        defer { isLoggingOut = false }
        await logoutAction()
    }
}
