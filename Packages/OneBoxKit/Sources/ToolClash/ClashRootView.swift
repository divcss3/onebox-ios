import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ClashRootView 是「Clash」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct ClashRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                ClashPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.clash.root")
    }
}

/// ClashPage 是整页：状态、运行模式、流量、订阅，以及代理组的列表；点一个组推入它的详情页。
private struct ClashPage: View {
    @State private var model: ClashViewModel

    init(context: ToolContext) {
        _model = State(initialValue: ClashViewModel(context: context))
    }

    var body: some View {
        PageScaffold { content }
            .refreshable { await model.refresh() }
            // 只在看得见的时候干活：被别的标签盖住或 App 进了后台就歇着，回来补读一次；推入组的详情页时本页并不「消失」，
            // 状态照常刷新，详情页才跟得上。整个页面被换掉时视图模型随之释放，轮询跟着停。
            .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
            .navigationDestination(for: String.self) { name in
                GroupPageView(model: model, name: name)
            }
    }

    @ViewBuilder
    private var content: some View {
        if let failure = model.failure {
            InlineAlert(
                title: model.state == nil ? ClashMessages.readFailureFirst : ClashMessages.readFailureStale,
                message: ClashMessages.readFailureNote(failure)
            ) {
                Task { await model.refresh() }
            }
        }
        if let down = model.down {
            InlineAlert(title: ClashFormat.problemTitle(down.problem), message: down.message) {
                Task { await model.refresh() }
            }
        }
        if model.state == nil, model.failure == nil {
            ClashPlaceholder()
        }
        if let live = model.live {
            loaded(live)
        }
    }

    private func loaded(_ state: ClashState) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            StatusCardView(state: state, updatedAt: model.updatedAt)
            ModeCardView(model: model, state: state)
            trafficSection(state)
            if state.hasSubscriptionBlock {
                SubscriptionSectionView(model: model, state: state)
            }
            groupsSection(state)
        }
    }

    @ViewBuilder
    private func trafficSection(_ state: ClashState) -> some View {
        let stats = state.stats(rate: model.rate)
        if stats.isEmpty {
            StaleNote(
                ClashMessages.trafficUnavailable, systemImage: "exclamationmark.triangle",
                identifier: "clash.trafficUnavailable")
        } else {
            TrafficView(stats: stats)
        }
    }

    /// groupsSection 是代理组的一个分组：一个组一行，点进去是它的详情页；模式不同时的提醒是分组下面的脚注。
    private func groupsSection(_ state: ClashState) -> some View {
        GroupedSection(ClashMessages.groupsTitle, footer: state.groupsNote.isEmpty ? nil : state.groupsNote) {
            if state.visibleGroups.isEmpty {
                EmptyHint(ClashMessages.noGroups)
                    .padding(Spacing.lg)
                    .accessibilityIdentifier("clash.noGroups")
            } else {
                ForEach(state.visibleGroups) { group in
                    NavigationLink(value: group.name) {
                        GroupedRow(group.name, subtitle: group.summary, showsChevron: true)
                    }
                    .buttonStyle(.groupedRow)
                    .accessibilityIdentifier("clash.group.\(group.name)")
                }
            }
        }
    }
}
