import OneBoxDesign
import SwiftUI

/// AgentThreadsSheet 是会话列表，从导航栏右侧的「会话」图标拉出来：选一个会话去看、写新会话、改名、删除、翻更早的。
/// 改名与删除只在这里做：列表项左滑或长按，导航栏上不放它们（Web 的对话头在窄屏上同样把它们收进列表）。
/// 列表用 `List`（左滑操作要靠它）而不是 `GroupedSection`，外观仍是圆角分组的样子。
struct AgentThreadsSheet: View {
    let model: AgentPageModel

    @Environment(\.dismiss) private var dismiss
    @State private var renaming: AgentRenameModel?
    /// deleteTarget 是要删的会话，isConfirmingDelete 是确认弹窗开着没有；两个分开存，弹窗收起时标题里的名字不会先变空。
    @State private var deleteTarget: AgentThread?
    @State private var isConfirmingDelete = false

    private var list: AgentThreadListModel { model.list }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Token.canvas)
                .navigationTitle(AgentMessages.threadsTitle)
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(AgentMessages.close) { dismiss() }
                            .accessibilityIdentifier("agent.threads.close")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(AgentMessages.newThread) {
                            model.startNew()
                            dismiss()
                        }
                        .accessibilityIdentifier("agent.threads.new")
                    }
                }
        }
        .sheet(item: $renaming) { rename in
            AgentRenameSheet(model: rename)
        }
        .alert(
            AgentMessages.deleteTitle(deleteTarget.map(AgentPresentation.title(of:)) ?? ""),
            isPresented: $isConfirmingDelete, presenting: deleteTarget
        ) { thread in
            // 弹窗按钮不设无障碍标识：设了之后每个按钮会在界面树里出现两次，界面测试按名字点会撞上两个。
            Button(AgentMessages.cancel, role: .cancel) {}
            Button(AgentMessages.delete, role: .destructive) {
                Task { await model.remove(thread.id) }
            }
        } message: { _ in
            Text(AgentMessages.deleteMessage)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agent.threads")
    }

    @ViewBuilder private var content: some View {
        switch list.state {
        case .loading:
            // 还没读回来时摆几行占位的骨架，比一行「正在加载…」不跳。
            OneBoxCard { LoadingPlaceholder(rows: 4) }
                .padding(Spacing.lg)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("agent.threads.loading")
        case .failed(let message):
            InlineAlert(message: message) { Task { await list.retry() } }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("agent.threads.failed")
                .padding(Spacing.lg)
                .frame(maxHeight: .infinity, alignment: .top)
        case .ready:
            if list.threads.isEmpty {
                // 外面再包一层是为了认得出「会话列表空了」，又不盖掉空状态自己的标识。
                VStack {
                    EmptyState(systemImage: "bubble.left.and.bubble.right", title: AgentMessages.noThreads)
                }
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("agent.threads.empty")
            } else {
                rows
            }
        }
    }

    private var rows: some View {
        List {
            if let failure = list.actionFailure {
                InlineAlert(message: failure)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("agent.threads.actionFailure")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(list.threads) { thread in
                    row(thread)
                }
                more
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("agent.threads.list")
    }

    private func row(_ thread: AgentThread) -> some View {
        let isRemoving = list.removingID == thread.id
        return Button {
            model.select(thread.id)
            dismiss()
        } label: {
            AgentThreadRow(thread: thread, isSelected: model.selectedID == thread.id)
        }
        .buttonStyle(.plain)
        .disabled(isRemoving)
        .opacity(isRemoving ? 0.5 : 1)
        .listRowBackground(Token.surface)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // 红色靠 `tint` 而不是 `role`：系统把 destructive 的滑动按钮染成它自己的红，不走 Token。
            Button(AgentMessages.delete) { askDelete(thread) }
                .tint(Token.danger)
                .accessibilityIdentifier("agent.thread.delete.\(thread.id)")
            Button(AgentMessages.rename) { beginRename(thread) }
                .tint(Token.accent)
                .accessibilityIdentifier("agent.thread.rename.\(thread.id)")
        }
        .contextMenu {
            Button(AgentMessages.rename, systemImage: "pencil") { beginRename(thread) }
            Button(AgentMessages.delete, systemImage: "trash", role: .destructive) { askDelete(thread) }
        }
        .accessibilityIdentifier("agent.thread.\(thread.id)")
    }

    /// more 是「更早的会话」：列表一次只给一页，要看旧的再翻；翻页失败写在按钮旁边，已有的不动。
    @ViewBuilder private var more: some View {
        if list.hasMore {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if !list.moreError.isEmpty {
                    Text(list.moreError)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("agent.threads.moreError")
                }
                Button {
                    Task { await list.loadMore() }
                } label: {
                    HStack(spacing: Spacing.sm) {
                        Text(AgentMessages.olderThreads)
                            .font(Typography.rowTitle)
                        Spacer(minLength: Spacing.sm)
                        if list.loadingMore {
                            ProgressView()
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(Token.link)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(list.loadingMore)
                .accessibilityValue(list.loadingMore ? "正在处理" : "")
                .accessibilityIdentifier("agent.threads.more")
            }
            .listRowBackground(Token.surface)
        }
    }

    private func beginRename(_ thread: AgentThread) {
        renaming = model.makeRenameModel(for: thread)
    }

    private func askDelete(_ thread: AgentThread) {
        deleteTarget = thread
        isConfirmingDelete = true
    }
}

/// AgentThreadRow 是会话列表里的一行：名字、第二行（运行中或最后动过的时间），正在看的会话右边打一个勾。
private struct AgentThreadRow: View {
    let thread: AgentThread
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(AgentPresentation.title(of: thread))
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                HStack(spacing: Spacing.sm) {
                    if thread.running { RunningDot() }
                    Text(AgentPresentation.meta(of: thread))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .monospacedDigit()
                }
            }
            Spacer(minLength: Spacing.sm)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(Typography.cardTitle)
                    .foregroundStyle(Token.accent)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isSelected ? AgentMessages.currentThread : "")
    }
}

/// RunningDot 是「运行中」的小圆点：呼吸闪动；系统要求减少动态效果时一动不动。会话列表与对话里的「Agent 正在工作…」共用。
struct RunningDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "circle.fill")
            .font(Typography.caption)
            .foregroundStyle(Token.accent)
            .symbolEffect(.pulse, isActive: !reduceMotion)
            .accessibilityHidden(true)
    }
}
