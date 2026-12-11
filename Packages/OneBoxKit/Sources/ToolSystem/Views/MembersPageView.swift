import OneBoxCore
import OneBoxDesign
import SwiftUI

/// MembersPageView 是「成员」二级页：说明与一张名单卡（超管一行，其后是每个成员），「添加成员」在导航栏右侧。
/// 点成员的一行是改授权（弹出对话框勾选应用），左划是删除（先在弹窗里确认），长按菜单两样都有。
/// 名单在上游（开发机）时只说明去哪里管，没有添加，也没有删除。
/// 左划只有 `List` 才有，所以整页是普通样式的 `List`，卡片由行自己画（见 `groupedListRow`）。
struct MembersPageView: View {
    let model: MembersViewModel

    /// editor 是正开着的添加或授权对话框的模型；每次打开都造新的，不带着上一次敲的字和勾。
    @State private var editor: MemberEditorModel?
    /// pendingRemoval 是正被问「确认删除吗」的成员：由页面持有、行只回调「我要删」，行重绘时弹窗不会被打断。
    @State private var pendingRemoval: Member?

    var body: some View {
        List {
            Text(SystemMessages.membersIntro)
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listBlock()
            content
        }
        .cardListStyle()
        .animated(value: model.payload?.members.map(\.id) ?? [])
        .refreshable { await model.load() }
        .navigationTitle(SystemMessages.membersTitle)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if model.payload != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    PageAction(SystemMessages.addMember, systemImage: "plus") {
                        editor = model.makeEditor(for: nil)
                    }
                    .accessibilityIdentifier("system.members.add")
                }
            }
        }
        // 走进这一页才读：根页面不为一个多数时候用不上的名单发请求；退回再进来不重读。
        .task { await model.loadIfNeeded() }
        .sheet(item: $editor) { editor in
            MemberEditorView(model: editor)
                .sheetDetents()
        }
        // 用 alert 而不是 confirmationDialog：后者在新系统上是个指向别处的气泡，还会省掉「取消」按钮。
        .alert(SystemMessages.removeTitle, isPresented: isConfirmingRemoval, presenting: pendingRemoval) { member in
            Button(SystemMessages.cancel, role: .cancel) {}
            Button(SystemMessages.confirmRemove, role: .destructive) {
                Task { await model.remove(member) }
            }
        } message: { member in
            Text(SystemMessages.removeMessage(member.email))
        }
    }

    private var isConfirmingRemoval: Binding<Bool> {
        Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } })
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 3) }
                .listBlock()
        case .upstream(let message):
            OneBoxCard {
                Text(message)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("system.members.upstream")
            }
            .listBlock()
        case .failed(let message):
            InlineAlert(title: SystemMessages.membersLoadFailureTitle, message: message) {
                Task { await model.load() }
            }
            .listBlock()
        case .ready(let payload):
            list(payload)
        }
    }

    /// list 是名单卡的各行：超管永远在最前面，其后是每个成员；没有成员时多一行「还没有成员。」，仍在同一张卡里。
    @ViewBuilder
    private func list(_ payload: MembersPayload) -> some View {
        let count = 1 + max(payload.members.count, 1)
        superRow(payload.superEmail)
            .groupedListRow(GroupedListPosition(index: 0, count: count))
        ForEach(Array(payload.members.enumerated()), id: \.element.id) { offset, member in
            MemberRowView(
                member: member, summary: model.summary(of: member), isRemoving: model.removingID == member.id,
                onGrant: { editor = model.makeEditor(for: member) },
                onRemove: { pendingRemoval = member }
            )
            .groupedListRow(GroupedListPosition(index: offset + 1, count: count))
        }
        if payload.members.isEmpty {
            EmptyHint(SystemMessages.noMembers)
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("system.members.empty")
                .groupedListRow(GroupedListPosition(index: 1, count: count))
        }
    }

    /// superRow 是超管自己：不能改也不能删，所以没有箭头。
    private func superRow(_ email: String) -> some View {
        GroupedRow(email, subtitle: SystemMessages.superSummary, titleFitsOnOneLine: true)
            .accessibilityIdentifier("system.members.super")
    }
}

/// MemberRowView 是名单里的一个成员：邮箱与授权了哪些应用。点一下改授权；左划与长按菜单里有删除。
private struct MemberRowView: View {
    let member: Member
    let summary: String
    let isRemoving: Bool
    let onGrant: () -> Void
    let onRemove: () -> Void

    var body: some View {
        Button(action: onGrant) {
            GroupedRow(member.email, subtitle: summary, showsChevron: true, titleFitsOnOneLine: true)
        }
        .buttonStyle(.groupedRow)
        .disabled(isRemoving)
        .opacity(isRemoving ? 0.5 : 1)
        .accessibilityHint("修改授权")
        .accessibilityIdentifier("system.members.row.\(member.id)")
        // 删除不用 `.destructive` 角色：那个角色会让系统当场播放「行被删掉」的动画，还没确认就把行收走。红色靠 `tint`。
        // 不允许划到底直接触发：删除成员会让他的全部登录立刻失效，要先看清「删除」再点。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(action: onRemove) {
                Text(SystemMessages.remove)
            }
            .tint(Color.danger)
            .accessibilityLabel(SystemMessages.removeLabel(member.email))
            .accessibilityIdentifier("system.members.row.\(member.id).remove")
        }
        .contextMenu {
            Button(action: onGrant) {
                Label(SystemMessages.grant, systemImage: "checkmark.shield")
            }
            .accessibilityLabel(SystemMessages.grantLabel(member.email))
            Button(role: .destructive, action: onRemove) {
                Label(SystemMessages.remove, systemImage: "trash")
            }
            .accessibilityLabel(SystemMessages.removeLabel(member.email))
        }
    }
}
