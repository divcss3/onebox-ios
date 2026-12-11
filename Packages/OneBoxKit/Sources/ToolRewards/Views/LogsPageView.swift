import OneBoxDesign
import SwiftUI

/// LogsPageView 是日志页：脚本最近的运行日志，最新的在最上面，排查登录失败、任务中断时看。
/// 推入时才去读；等宽字体、可以选中复制；错误红、警告琥珀、其余是次要色。「刷新」在导航栏右侧。
struct LogsPageView: View {
    @State private var model: LogsViewModel

    init(api: any RewardsAPI) {
        _model = State(initialValue: LogsViewModel(api: api))
    }

    var body: some View {
        PageScaffold {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(RewardsMessages.logsNote)
                    .font(Typography.note)
                    .foregroundStyle(.inkSoft)
                    .padding(.horizontal, Spacing.lg)
                    .accessibilityIdentifier("rewards.logs.note")
                content
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("rewards.logs")
        }
        .refreshable { await model.load() }
        .task { await model.start() }
        .navigationTitle(RewardsMessages.logsTitle)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PageAction(RewardsMessages.refresh, systemImage: "arrow.clockwise", isLoading: model.isLoading) {
                    Task { await model.load() }
                }
                .accessibilityIdentifier("rewards.logs.refresh")
            }
        }
    }

    /// content 摆四种状态：读的路上是一块骨架，读不到是带「重试」的失败提示，没有日志是一句话，有就是等宽的行。
    /// 已经有内容时刷新失败，行照旧、上面多一句「暂时刷新不了」。
    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 6) }
        case .failed(let message):
            InlineAlert(title: RewardsMessages.logsLoadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let entries):
            if model.refreshFailed {
                StaleNote()
            }
            if entries.isEmpty {
                GroupedSection { EmptyHint(RewardsMessages.noLogs).padding(Spacing.lg) }
            } else {
                lines(entries)
            }
        }
    }

    /// lines 里用 `LazyVStack`：最多 200 行，不必一次全建出来。
    private func lines(_ entries: [LogEntry]) -> some View {
        GroupedSection {
            LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(Array(entries.enumerated()), id: \.offset) { offset, entry in
                    LogLineView(entry: entry)
                        .accessibilityIdentifier("rewards.logs.line.\(offset)")
                }
            }
            .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.logs.list")
    }
}

/// LogLineView 是日志的一行：时间 [名字] 内容。颜色之外，旁白里还补一个「错误」「警告」，看不见颜色的人也分得出。
struct LogLineView: View {
    let entry: LogEntry

    var body: some View {
        let line = RewardsHistory.logLine(entry)
        Text(line)
            .font(Typography.caption.monospaced())
            .foregroundStyle(RewardsHistory.logTone(entry.level).textColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .accessibilityLabel(RewardsHistory.levelWord(entry.level).map { "\($0)：\(line)" } ?? line)
    }
}
