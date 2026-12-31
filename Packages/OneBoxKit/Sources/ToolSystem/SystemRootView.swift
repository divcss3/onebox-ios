import OneBoxCore
import OneBoxDesign
import SwiftUI

/// SystemRootView 是「系统管理」的根视图：等外壳放进 `ToolContext` 之后才有内容。
public struct SystemRootView: View {
    @Environment(\.toolContext) private var context

    public init() {}

    public var body: some View {
        Group {
            if let context {
                SystemPage(context: context)
            }
        }
        // 容器上的标识会盖掉子元素的，要配 `.contain`（见 docs/ios.md「标签栏与「更多」」一节里的坑）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.system.root")
    }
}

/// SystemRoute 是根页能推入的二级页：成员名单、日志，或某一组设置（按组 id）。
private enum SystemRoute: Hashable {
    case members
    case logs
    case group(String)
}

/// SystemPage 是整页：成员与设置分成两张分组卡片排成一列，点一行推入它的详情页。
/// Web 是大屏左侧栏、手机右下角悬浮按钮切分区；iOS 的做法是分组列表加推入，和系统「设置」一样。
/// 成员的入口不依赖设置读得到读不到：两者是各自的接口，一边失败不该挡住另一边。
private struct SystemPage: View {
    let context: ToolContext
    @State private var model: SystemViewModel
    @State private var members: MembersViewModel

    init(context: ToolContext) {
        self.context = context
        _model = State(initialValue: SystemViewModel(context: context))
        _members = State(initialValue: MembersViewModel(context: context))
    }

    var body: some View {
        PageScaffold {
            membersSection
            settings
        }
        .refreshable { await model.load() }
        // 第一次出现才读：推入某一组再退回来不重读，没保存的输入才不会被冲掉。
        .task { await model.loadIfNeeded() }
        .navigationDestination(for: SystemRoute.self) { route in
            switch route {
            case .members: MembersPageView(model: members)
            case .logs: SystemLogsPageView(context: context)
            case .group(let id): GroupPageView(model: model, id: id, context: context)
            }
        }
    }

    private var membersSection: some View {
        GroupedSection {
            NavigationLink(value: SystemRoute.members) {
                GroupedRow(
                    SystemMessages.membersTitle, subtitle: SystemMessages.membersIntro, systemImage: "person.2",
                    showsChevron: true)
            }
            .buttonStyle(.groupedRow)
            .accessibilityIdentifier("system.row.members")
            NavigationLink(value: SystemRoute.logs) {
                GroupedRow(
                    SystemMessages.logsTitle, subtitle: SystemMessages.logsIntro,
                    systemImage: "doc.text.magnifyingglass", showsChevron: true)
            }
            .buttonStyle(.groupedRow)
            .accessibilityIdentifier("system.row.logs")
        }
    }

    @ViewBuilder
    private var settings: some View {
        switch model.state {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 4) }
        case .failed(let message):
            InlineAlert(title: SystemMessages.loadFailureTitle, message: message) {
                Task { await model.load() }
            }
        case .loaded(let groups):
            // 没有一组时不画空卡片。
            if !groups.isEmpty {
                GroupedSection {
                    ForEach(groups) { group in
                        NavigationLink(value: SystemRoute.group(group.id)) {
                            GroupedRow(
                                group.group.title,
                                subtitle: group.group.description.isEmpty ? nil : group.group.description,
                                systemImage: GroupSymbol.name(for: group.id), showsChevron: true)
                        }
                        .buttonStyle(.groupedRow)
                        .accessibilityIdentifier("system.row.\(group.id)")
                    }
                }
            }
        }
    }
}
