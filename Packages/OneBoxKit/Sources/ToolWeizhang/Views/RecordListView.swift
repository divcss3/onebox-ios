import OneBoxCore
import OneBoxDesign
import SwiftUI

/// RecordListView 是三个上游标签里的内容：顶部「共 N 条」与「刷新」，下面是一页页接下去的卡片。
/// 滚到末尾自动取下一页；取不到时留一个「重试」，不自己再试（连着失败只会让界面一直闪）。
struct RecordListView: View {
    let model: RecordListModel
    /// openProfile 是点「去填写」：打开举报人资料。
    let openProfile: () -> Void

    var body: some View {
        // 外层不要再套标识符：它会把里面总数、刷新、列表、提示的标识符都改成同一个名字，界面测试就找不到它们。
        Group {
            if model.ready {
                list
            } else {
                unready
            }
        }
    }

    // MARK: 资料没填齐

    private var unready: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(WeizhangMessages.recordsUnreadyTitle)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.warning)
                    Text(WeizhangMessages.recordsUnreadyDetail)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                }
                OneBoxButton(WeizhangMessages.fillProfile, variant: .secondary, size: .small, action: openProfile)
                    .accessibilityIdentifier("weizhang.records.fill")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.records.unready")
    }

    // MARK: 列表

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            toolbar
            body(for: model.phase)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Group {
                if let total = model.total {
                    Text(WeizhangMessages.recordsTotal(total))
                        .accessibilityIdentifier("weizhang.records.total")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.inkSoft)
            Spacer(minLength: 0)
            OneBoxButton(WeizhangMessages.recordsRefresh, systemImage: "arrow.clockwise", variant: .plain, size: .small)
            {
                Task { await model.restart() }
            }
            .disabled(model.phase == .loading)
            .accessibilityIdentifier("weizhang.records.refresh")
        }
    }

    @ViewBuilder
    private func body(for phase: RecordListModel.Phase) -> some View {
        switch phase {
        case .loading:
            Text(LoadMessages.loading)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.records.loading")
        case .failed(let message):
            InlineAlert(title: WeizhangMessages.recordsFailureTitle, message: message) {
                Task { await model.restart() }
            }
        case .ready:
            if model.items.isEmpty {
                if let text = WeizhangMessages.recordsEmpty(status: model.status) {
                    EmptyHint(text)
                        .accessibilityIdentifier("weizhang.records.empty")
                }
            } else {
                cards
            }
        }
    }

    /// cards 用惰性的栈：哨兵在栈的最后，只有滚到快到末尾时它才会被造出来，「滚到底再取下一页」靠的就是这个。
    private var cards: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(model.items) { record in
                RecordCardView(record: record) { model.showDetail(record) }
            }
            footer
        }
        .accessibilityIdentifier("weizhang.records.list")
    }

    @ViewBuilder
    private var footer: some View {
        switch model.more {
        case .loading:
            Text(LoadMessages.loading)
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .accessibilityIdentifier("weizhang.records.moreLoading")
        case .failed(let message):
            OneBoxCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(WeizhangMessages.recordsMoreFailure(message))
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                    OneBoxButton(WeizhangMessages.retry, variant: .secondary, size: .small) {
                        Task { await model.loadMore() }
                    }
                    .accessibilityIdentifier("weizhang.records.moreRetry")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("weizhang.records.moreFailed")
        case .idle:
            if model.hasMore {
                // 每取完一页换一个新的哨兵：末尾若还在视野里（屏幕大、卡片少），新的一出现就会再取下一页。
                Color.clear
                    .frame(height: 1)
                    .id(model.page)
                    .onAppear { Task { await model.loadMore() } }
                    .accessibilityHidden(true)
            } else {
                Text(WeizhangMessages.recordsNoMore)
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .accessibilityIdentifier("weizhang.records.noMore")
            }
        }
    }
}
