import OneBoxCore
import OneBoxDesign
import SwiftUI

/// V2exTabsEditorSession 是一次「管理标签」弹层的全部状态；每次打开都新建，草稿不带到下一次。
struct V2exTabsEditorSession: Identifiable {
    let id = UUID()
    let model: V2exTabsEditorModel
}

/// V2exTabsSheet 是「管理标签」弹层：顶部是签到状态与手动签到，下面是当前标签（可上移、下移、移除）、
/// 添加首页板块、搜索并添加节点；右上角保存。
struct V2exTabsSheet: View {
    @State private var model: V2exTabsEditorModel
    let checkin: V2exCheckinModel
    let onSaved: (TabsResponse) async -> Void

    @Environment(\.dismiss) private var dismiss

    init(session: V2exTabsEditorSession, checkin: V2exCheckinModel, onSaved: @escaping (TabsResponse) async -> Void) {
        _model = State(initialValue: session.model)
        self.checkin = checkin
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            PageScaffold(spacing: Spacing.lg) {
                V2exCheckinView(model: checkin)
                Text(V2exMessages.tabsDescription)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
                currentTabsSection
                homeSection
                nodeSection
            }
            .navigationTitle(V2exMessages.manageTabs)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(V2exMessages.cancel) { dismiss() }
                        .disabled(model.saving)
                        .accessibilityIdentifier("v2ex.cancelTabs")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.saving {
                        ProgressView()
                    } else {
                        Button(V2exMessages.save) { save() }
                            .disabled(model.saveDisabled)
                            .accessibilityIdentifier("v2ex.saveTabs")
                    }
                }
            }
        }
        .interactiveDismissDisabled(model.saving)
        .task { await model.searchNodes() }
        .task { await checkin.load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.tabsSheet")
    }

    private func save() {
        Task {
            if let result = await model.save() {
                await onSaved(result)
                dismiss()
            }
        }
    }

    // MARK: 当前标签

    private var currentTabsSection: some View {
        GroupedSection(V2exMessages.currentTabs) {
            if model.draft.isEmpty {
                EmptyHint(V2exMessages.tabsAtLeastOne)
                    .padding(Spacing.lg)
            } else {
                ForEach(Array(model.draft.enumerated()), id: \.element.tabID) { index, tab in
                    tabRow(tab, index: index)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.currentTabs")
    }

    private func tabRow(_ tab: V2exTab, index: Int) -> some View {
        let canMoveUp = !model.saving && index > 0
        let canMoveDown = !model.saving && index < model.draft.count - 1
        let canRemove = !model.saving && model.draft.count > 1
        return HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(tab.title)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .accessibilityIdentifier("v2ex.draftTab.\(tab.tabID)")
                Text(tab.kind == .home ? V2exMessages.homeKind : V2exMessages.nodeKind(tab.target))
                    .font(Typography.note)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.sm)
            HStack(spacing: 0) {
                iconButton(
                    "arrow.up", label: V2exMessages.moveUpLabel(tab.title),
                    identifier: "v2ex.tab.up.\(tab.tabID)", enabled: canMoveUp
                ) {
                    model.move(index: index, delta: -1)
                }
                iconButton(
                    "arrow.down", label: V2exMessages.moveDownLabel(tab.title),
                    identifier: "v2ex.tab.down.\(tab.tabID)", enabled: canMoveDown
                ) {
                    model.move(index: index, delta: 1)
                }
                iconButton(
                    "trash", label: V2exMessages.removeLabel(tab.title),
                    identifier: "v2ex.tab.remove.\(tab.tabID)", enabled: canRemove
                ) {
                    model.remove(index: index)
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.minTapTarget)
    }

    private func iconButton(
        _ systemImage: String, label: String, identifier: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(Typography.icon)
                .foregroundStyle(enabled ? Token.link : Token.inkMuted)
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    // MARK: 添加首页板块

    private var homeSection: some View {
        GroupedSection(V2exMessages.homeSection) {
            if model.homeOptions.isEmpty {
                EmptyHint(V2exMessages.noHomeOptions)
                    .padding(Spacing.lg)
            } else {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    WrapLayout(spacing: Spacing.sm, lineSpacing: Spacing.sm) {
                        ForEach(model.homeOptions, id: \.target) { option in
                            let added = model.hasTab(kind: .home, target: option.target)
                            OneBoxButton(
                                option.title, systemImage: added ? "checkmark" : "plus", variant: .secondary,
                                size: .small
                            ) {
                                model.addHome(option)
                            }
                            .disabled(model.saving || !model.canAddMore || added)
                            .accessibilityIdentifier("v2ex.addHome.\(option.target)")
                        }
                    }
                    if !model.canAddMore {
                        Text(V2exMessages.tabsMaxed)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.inkSoft)
                            .accessibilityIdentifier("v2ex.tabsMaxed")
                    }
                }
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: 添加节点

    private var nodeSection: some View {
        GroupedSection(V2exMessages.nodeSection) {
            nodeSearchBlock
            if model.nodesState == .loading {
                Text(V2exMessages.searchingNodes)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
                    .padding(.vertical, Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("v2ex.nodes.loading")
            } else if model.nodesState == .failed {
                InlineAlert(message: model.nodesError) {
                    Task { await model.searchNodes() }
                }
                .padding(Spacing.lg)
                .accessibilityIdentifier("v2ex.nodes.error")
            } else if model.nodesState == .ready, model.nodeResults.isEmpty {
                EmptyHint(V2exMessages.noNodes)
                    .padding(Spacing.lg)
                    .accessibilityIdentifier("v2ex.nodes.empty")
            } else if model.nodesState == .ready {
                ForEach(model.nodeResults) { node in
                    nodeRow(node)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("v2ex.nodesSection")
    }

    private var nodeSearchBlock: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            OneBoxTextField(
                V2exMessages.nodeSearchLabel, text: $model.nodeQuery,
                placeholder: V2exMessages.nodeSearchPlaceholder, maxLength: 50,
                identifier: "v2ex.nodeQuery", onSubmit: { Task { await model.searchNodes() } }
            )
            HStack {
                Spacer(minLength: 0)
                OneBoxButton(
                    V2exMessages.search, systemImage: "magnifyingglass", variant: .secondary, size: .small,
                    isLoading: model.nodesState == .loading
                ) {
                    Task { await model.searchNodes() }
                }
                .disabled(model.nodesState == .loading)
                .accessibilityIdentifier("v2ex.searchNodes")
            }
            if !model.canAddMore {
                Text(V2exMessages.tabsMaxed)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("v2ex.tabsMaxed")
            }
        }
        .padding(Spacing.lg)
    }

    private func nodeRow(_ node: NodeOption) -> some View {
        let added = model.hasTab(kind: .node, target: node.name)
        let title = node.title.isEmpty ? node.name : node.title
        return HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(node.name)
                    .font(Typography.note)
                    .foregroundStyle(.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.sm)
            OneBoxButton(added ? V2exMessages.added : V2exMessages.add, variant: .secondary, size: .small) {
                model.addNode(node)
            }
            .disabled(model.saving || !model.canAddMore || added)
            .accessibilityLabel(added ? "\(V2exMessages.added) \(title)" : V2exMessages.addNodeLabel(title))
            .accessibilityIdentifier("v2ex.addNode.\(node.name)")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Metrics.minTapTarget)
    }
}
