import OneBoxDesign
import SwiftUI

/// GroupPageView 是一个代理组的详情页：成员的列表，点一个就选它；「测速」「取消固定」是导航栏右侧的图标。
/// 内容跟着视图模型走：选完、测速完之后重读到的状态会直接显示在这里；页面开着时组被去掉了，就说明一句并让人退回去。
struct GroupPageView: View {
    let model: ClashViewModel
    let name: String

    var body: some View {
        PageScaffold {
            if let group = model.group(named: name) {
                if group.nodes.isEmpty {
                    emptySection(group)
                } else {
                    nodesSection(group)
                }
            } else {
                GroupedSection {
                    EmptyHint(ClashMessages.groupGone)
                        .padding(Spacing.lg)
                        .accessibilityIdentifier("clash.groupGone")
                }
            }
        }
        .refreshable { await model.refresh() }
        .navigationTitle(name)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if let group = model.group(named: name) {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if group.isPinned {
                        PageAction(
                            ClashMessages.unpin, systemImage: "pin.slash",
                            isLoading: model.busyKind(in: group.name) == .unpin
                        ) {
                            Task { await model.unpin(group: group.name) }
                        }
                        .disabled(model.isLocked)
                        .accessibilityIdentifier("clash.group.unpin")
                    }
                    PageAction(
                        ClashMessages.test, systemImage: "speedometer",
                        isLoading: model.busyKind(in: group.name) == .test
                    ) {
                        Task { await model.test(group: group.name) }
                    }
                    .disabled(model.isLocked)
                    .accessibilityIdentifier("clash.group.test")
                }
            }
        }
    }

    /// nodesSection 是成员的分组：小标题写类型与当前节点，自动分配的组在下面加一句脚注说明为什么不能选。
    /// 发丝线从名字的左边起，和打勾的位置对齐。
    private func nodesSection(_ group: ClashGroup) -> some View {
        GroupedSection(
            group.summary, footer: group.selectable ? nil : ClashMessages.notSelectable,
            separatorInset: Spacing.lg + NodeRowView.markWidth + Spacing.md
        ) {
            ForEach(group.nodes) { node in
                row(node, in: group)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clash.group.nodes")
    }

    private func emptySection(_ group: ClashGroup) -> some View {
        GroupedSection(group.summary, footer: group.selectable ? nil : ClashMessages.notSelectable) {
            EmptyHint(ClashMessages.emptyGroup)
                .padding(Spacing.lg)
                .accessibilityIdentifier("clash.group.empty")
        }
    }

    @ViewBuilder private func row(_ node: ClashNode, in group: ClashGroup) -> some View {
        let isSelecting = model.selecting(in: group.name) == node.name
        let content = NodeRowView(
            node: node, isCurrent: node.name == group.now, isPinned: node.name == group.fixed,
            isSelecting: isSelecting)
        if group.selectable {
            Button {
                Task { await model.select(group: group.name, node: node.name) }
            } label: {
                content
            }
            .buttonStyle(.groupedRow)
            .disabled(model.isLocked)
            .accessibilityAddTraits(node.name == group.now ? .isSelected : [])
            .accessibilityIdentifier("clash.node.\(node.name)")
        } else {
            content
                .accessibilityIdentifier("clash.node.\(node.name)")
        }
    }
}

/// NodeRowView 是成员列表里的一行：当前在用的打勾，名字下面是类型（被钉住的再加一句「已固定」），右边是延迟。
struct NodeRowView: View {
    /// markWidth 是打勾那一列在标准字号下的宽，分组里的发丝线据此从名字的左边起。
    static let markWidth: CGFloat = 22

    let node: ClashNode
    let isCurrent: Bool
    let isPinned: Bool
    let isSelecting: Bool

    @ScaledMetric(relativeTo: .body) private var markSize = NodeRowView.markWidth

    private var detail: String {
        [node.type, isPinned ? ClashMessages.pinnedDetail : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(node.name)
                .font(Typography.rowTitle.weight(.medium))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
            if !detail.isEmpty {
                Text(detail)
                    .font(Typography.caption)
                    .foregroundStyle(.inkSoft)
            }
        }
    }

    private var delay: some View {
        Text(ClashFormat.delay(node.delay))
            .font(Typography.rowDetail.monospacedDigit())
            .foregroundStyle(ClashFormat.delayTone(node.delay).color)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            mark
            // 无障碍字号下名字与延迟挤在一行，名字会被挤成一字一行：延迟换到名字下面。
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    title
                    Spacer(minLength: Spacing.sm)
                    delay
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    title
                    delay
                }
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// mark 占着固定的宽：打勾与否名字都对得齐；正在选的这一行换成转圈。
    @ViewBuilder private var mark: some View {
        ZStack {
            if isSelecting {
                ProgressView()
            } else if isCurrent {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Token.accent)
            }
        }
        .frame(width: markSize, height: markSize)
        .accessibilityHidden(true)
    }
}
