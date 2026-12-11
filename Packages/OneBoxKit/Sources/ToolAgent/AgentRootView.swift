import OneBoxCore
import OneBoxDesign
import SwiftUI

/// AgentRootView 是「Agent」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct AgentRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                AgentPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.agent.root")
    }
}

/// AgentScrollMetrics 是整页滚动时要盯着的两个量：离底部还有多远，以及可见区域有多高（键盘升起、输入框长高时它会变矮）。
private struct AgentScrollMetrics: Equatable {
    var distanceToBottom: CGFloat
    var viewportHeight: CGFloat
}

/// AgentPage 是整页：Codex 服务有问题时顶上一条横幅，下面是说明或对话、用量，输入条贴在底部。
/// 会话的名字是导航栏的标题，「会话」与「新会话」是导航栏右侧的图标；会话列表在点「会话」后从下面拉出来。
/// 整个页面一起滚（输入条在滚动区之外），所以「跟着最新的内容往下走」做在这一层。
private struct AgentPage: View {
    @State private var model: AgentPageModel
    @State private var showsThreads = false
    @State private var position = ScrollPosition(edge: .top)
    /// stuck 说明用户贴着底部：新内容出来时页面跟着往下走；用户往上翻了就不再打扰他。
    @State private var stuck = true
    /// userScrolling 说明此刻是手在拖或惯性滑动：只有这时离底部的距离才反映用户的意思，内容长高造成的变化不算。
    @State private var userScrolling = false

    init(context: ToolContext) {
        let api = LiveAgentAPI(client: context.api)
        let session = AgentSessionModel(api: api, stream: api, toasts: context.toasts)
        _model = State(
            initialValue: AgentPageModel(api: api, session: session, toasts: context.toasts))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let banner = model.status.banner {
                    AgentBannerView(banner: banner) {
                        Task { await model.status.refresh() }
                    }
                }
                if model.selectedID == nil {
                    AgentIntroView(model: model)
                } else {
                    AgentConversationView(model: model)
                }
                if model.showsUsage {
                    AgentUsageView(summary: model.usageSummary)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.canvas)
        .toolbar {
            ToolbarItem(placement: .principal) {
                AgentTitleView(title: model.title, provider: model.selectedID == nil ? nil : model.activeProvider)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                // 「新会话」只在看已有会话时才有：已经在写新会话时它没有可去的地方。「会话」始终在最右边，位置不跟着变。
                if model.selectedID != nil {
                    PageAction(AgentMessages.newThread, systemImage: "square.and.pencil") { model.startNew() }
                        .accessibilityIdentifier("agent.new")
                }
                PageAction(AgentMessages.threadsTitle, systemImage: "list.bullet") { showsThreads = true }
                    .accessibilityIdentifier("agent.threads.open")
            }
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .onScrollPhaseChange { _, phase in
            userScrolling = phase == .interacting || phase == .decelerating
        }
        .onScrollGeometryChange(for: AgentScrollMetrics.self) { geometry in
            // 可见区域的底边是容器底边减去底部的内边距（输入条与键盘占的地方）。
            let viewport = geometry.containerSize.height - geometry.contentInsets.bottom
            return AgentScrollMetrics(
                distanceToBottom: geometry.contentSize.height - geometry.contentOffset.y - viewport,
                viewportHeight: viewport)
        } action: { old, new in
            follow(old: old, new: new)
        }
        .onChange(of: model.session.turns) { old, new in
            if let anchor = AgentScrollRules.prependedAnchor(previous: old, now: new) {
                // 更早的回合接在前面：把原来的第一个回合留在眼前，用户正在看的那一屏不会被顶走。
                position.scrollTo(id: anchor, anchor: .top)
            } else if stuck {
                position.scrollTo(edge: .bottom)
            }
        }
        .onChange(of: model.session.phase) { _, phase in
            // 刚打开一个会话：总是从最新的地方看起。
            guard phase == .ready else { return }
            stuck = true
            position.scrollTo(edge: .bottom)
        }
        .onChange(of: model.selectedID) { _, selected in
            if selected == nil { position.scrollTo(edge: .top) }
        }
        .onChange(of: model.session.running) { _, running in
            // 回复是一点点长出来的，读屏软件只需要知道「开始了」和「结束了」。
            if model.session.phase == .ready {
                AccessibilityNotification.Announcement(running ? AgentMessages.replying : AgentMessages.replyDone)
                    .post()
            }
            Task { await model.runningChanged(to: running) }
        }
        .overlay(alignment: .bottomTrailing) { toBottomButton }
        .safeAreaBar(edge: .bottom) { AgentComposerView(model: model) }
        .refreshable { await model.refresh() }
        // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；整个页面被换掉时视图模型随之释放，轮询跟着停。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
        .sheet(isPresented: $showsThreads) {
            AgentThreadsSheet(model: model).sheetDetents()
        }
    }

    /// follow 在滚动的量变了时决定要不要跟：手在滚就记下用户贴没贴着底部；不是手在滚、又贴着底部时，
    /// 可见区域变矮了（键盘升起、输入框长高）要接着贴住底部，不然最新的内容被盖在输入条后面。
    private func follow(old: AgentScrollMetrics, new: AgentScrollMetrics) {
        if userScrolling {
            stuck = AgentScrollRules.isStuck(distanceToBottom: new.distanceToBottom)
        } else if stuck, new.viewportHeight != old.viewportHeight, model.selectedID != nil {
            position.scrollTo(edge: .bottom)
        }
    }

    /// toBottomButton 在用户往上翻着读、新内容又在来时浮在右下角：一下回到最新的地方，并重新跟着走。
    /// 浮在内容之上，所以是玻璃的圆钮；只画图标，名字在无障碍标签里。
    @ViewBuilder private var toBottomButton: some View {
        if !stuck, model.selectedID != nil, model.session.running {
            Button {
                stuck = true
                withAnimation(Motion.snappy) { position.scrollTo(edge: .bottom) }
            } label: {
                Image(systemName: "arrow.down")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.floating)
            .accessibilityLabel(AgentMessages.scrollToBottom)
            .padding(Spacing.lg)
            .accessibilityIdentifier("agent.scrollToBottom")
            .transition(.opacity.combined(with: .scale(scale: 0.8)))
        }
    }
}
