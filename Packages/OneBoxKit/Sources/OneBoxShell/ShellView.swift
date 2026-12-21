import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ShellRuntime 把外壳要长期持有的几个对象放在一起，由 `ShellView` 的 `@State` 建一次、整个登录期间复用：
/// 视图结构体每次刷新都会重新初始化，对象却不能跟着重建（提示、图片缓存、页脚读数都有状态）。
@MainActor
final class ShellRuntime {
    let model: ShellModel
    let footer: ServerFooterModel
    let toasts = ToastCenter()
    let images = RemoteImageCache()
    let context: ToolContext

    init(
        identity: Identity, tools: [ToolDescriptor], layout: ShellLayout, openToolID: String?, api: APIClient,
        server: ServerInfo, logout: @escaping @MainActor () async -> Void
    ) {
        let model = ShellModel(
            identity: identity, tools: tools, layout: layout, openToolID: openToolID, logout: logout)
        let toasts = toasts
        self.model = model
        footer = ServerFooterModel(api: api)
        context = model.toolContext(api: api, server: server, toasts: toasts, images: images)
    }
}

/// ShellView 是登录之后的外壳：系统的标签栏（iOS 26 上是浮在内容之上的液态玻璃），默认是币安、基金、服务器监控，最后一项「更多」。
/// 每个应用占一个标签、各自一个 `NavigationStack`，切换标签时页面的状态都留着；标题居中、内联，是应用名，右侧的操作按钮由应用页自己放。
/// 「更多」是其余应用、账号与页脚；点开其中一个应用，推入「更多」自己的导航栈。
/// 外壳只认应用的元数据与身份，不认识任何一个具体的应用；工具要用的一切经环境里的 `ToolContext` 取。
public struct ShellView: View {
    @State private var runtime: ShellRuntime
    /// showsLeaveDialog 与 `pendingLeave` 同步：确认框是否在屏幕上由视图自己记，系统收起它时不直接动模型（见 `leaveDialogDismissed`）。
    @State private var showsLeaveDialog = false

    private let appVersion: String

    /// init 的 `openToolID` 是启动参数指定的应用（只有调试与界面测试用）；`logout` 是真正去退出登录的动作。
    public init(
        identity: Identity, tools: [ToolDescriptor], layout: ShellLayout, openToolID: String? = nil, api: APIClient,
        server: ServerInfo, appVersion: String, logout: @escaping @MainActor () async -> Void
    ) {
        _runtime = State(
            wrappedValue: ShellRuntime(
                identity: identity, tools: tools, layout: layout, openToolID: openToolID, api: api, server: server,
                logout: logout))
        self.appVersion = appVersion
    }

    public var body: some View {
        @Bindable var model = runtime.model
        TabView(selection: $model.selection) {
            ForEach(model.tabTools, id: \.meta.id) { tool in
                Tab(
                    tool.meta.title, systemImage: model.layout.symbol(for: tool.meta.id),
                    value: ShellTab.tool(tool.meta.id)
                ) {
                    ToolTabPage(tool: tool, runtime: runtime)
                }
            }
            Tab(ShellLayout.moreTitle, systemImage: ShellLayout.moreSymbol, value: ShellTab.more) {
                MoreTabPage(runtime: runtime, appVersion: appVersion)
            }
        }
        // 用 alert 而不是 confirmationDialog：后者在新系统上以气泡形式出现，会省掉「取消」按钮，「继续编辑」就没了。
        .alert("要离开吗？", isPresented: $showsLeaveDialog) {
            Button("继续编辑", role: .cancel) { model.cancelLeave() }
            Button("离开", role: .destructive) { Task { await model.confirmLeave() } }
        } message: {
            Text(model.leaveGuard.message)
        }
        .onChange(of: model.pendingLeave) { _, pending in showsLeaveDialog = pending != nil }
        .onChange(of: showsLeaveDialog) { _, shown in
            if !shown { leaveDialogDismissed() }
        }
        // 提示放进高出弹层与 alert 的独立窗口，整个外壳只挂一次。
        .background { ToastOverlayHost(runtime.toasts) }
        // 退出登录或换人时整座外壳会消失；把任何页面临时放开的横屏收回，登录页始终保持竖屏。
        .onDisappear { runtime.context.orientation.reset() }
    }

    /// leaveDialogDismissed 在确认框被收起后补一刀：alert 只能经按钮收起，但系统不保证按钮的动作先于绑定复位，所以等一拍再看；
    /// 到那时待确认还挂着，说明没有任何按钮动作领走它（框是系统自己收起的），就当作「继续编辑」，免得停在半路。
    private func leaveDialogDismissed() {
        let model = runtime.model
        Task { @MainActor in
            await Task.yield()
            if model.pendingLeave != nil { model.cancelLeave() }
        }
    }
}

/// ToolTabPage 是标签栏里一个应用的页面：自己的导航栈，根视图是应用的根视图，标题是注册表里的应用名。
/// 切走时这一页不销毁，所以用环境值 `toolIsActive` 告诉应用「现在看不见你」，它据此停掉后台的轮询。
private struct ToolTabPage: View {
    let tool: ToolDescriptor
    let runtime: ShellRuntime

    var body: some View {
        NavigationStack {
            tool.makeRoot()
                .navigationTitle(tool.meta.title)
                .toolbarTitleDisplayMode(.inline)
        }
        .environment(\.toolContext, runtime.context)
        .environment(\.toolIsActive, runtime.model.selection == .tool(tool.meta.id))
    }
}

/// MoreTabPage 是「更多」标签：根是应用列表、账号与页脚，点一个应用推入它。
/// 推入了哪个应用与栈的路径都记在模型里（有没做完的内容时能拦住退出）。路径用 `NavigationPath` 而不是 `[MoreRoute]`
/// 或 `navigationDestination(item:)`：它们压不进别的类型的值，应用自己用 `NavigationLink(value:)` 往下推的页面
/// （Clash 的分组、系统管理的分组……）点了没有反应。
private struct MoreTabPage: View {
    let runtime: ShellRuntime
    let appVersion: String

    var body: some View {
        let model = runtime.model
        NavigationStack(path: Binding(get: { model.morePath }, set: { model.setMorePath($0) })) {
            MoreView(
                model: model, footer: runtime.footer, appVersion: appVersion, api: runtime.context.api,
                toasts: runtime.toasts
            )
            .navigationDestination(for: MoreRoute.self) { route in
                MoreToolPage(route: route, runtime: runtime)
            }
        }
        .environment(\.toolContext, runtime.context)
    }
}

/// MoreToolPage 是「更多」里推入的一个应用。应用有没做完的内容时，系统的返回键换成自绘的：它要先问一声；
/// 隐藏系统返回键的同时，侧滑返回也跟着关了，所以没有绕过确认的路。
private struct MoreToolPage: View {
    let route: MoreRoute
    let runtime: ShellRuntime

    var body: some View {
        let model = runtime.model
        if let tool = model.tools.first(where: { $0.meta.id == route.toolID }) {
            tool.makeRoot()
                .navigationTitle(tool.meta.title)
                .toolbarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(model.leaveGuard.isDirty)
                .toolbar {
                    if model.leaveGuard.isDirty {
                        ToolbarItem(placement: .navigation) {
                            Button {
                                model.requestCloseTool()
                            } label: {
                                Label(ShellLayout.moreTitle, systemImage: "chevron.backward")
                            }
                            .accessibilityIdentifier("more.back")
                        }
                    }
                }
                .environment(\.toolIsActive, model.selection == .more)
        }
    }
}
