import Foundation
import OneBoxCore
import OneBoxDesign
import SwiftUI

/// SystemLogsPageView 是「日志」二级页：筛选条件、刷新与复制，下面是最新在前的等宽日志行。
/// 只读查看本机白名单 systemd 服务，数据来自 `GET /api/system/logs`。
struct SystemLogsPageView: View {
    @State private var model: SystemLogsViewModel

    init(context: ToolContext) {
        _model = State(initialValue: SystemLogsViewModel(context: context))
    }

    var body: some View {
        PageScaffold {
            Text(SystemMessages.logsIntro)
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("system.logs.note")
            filters
            content
        }
        .refreshable { await model.refresh() }
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
        .navigationTitle(SystemMessages.logsTitle)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PageAction(
                    SystemMessages.refresh, systemImage: "arrow.clockwise", isLoading: model.isLoading
                ) {
                    Task { await model.refresh() }
                }
                .accessibilityIdentifier("system.logs.refresh")
                PageAction(SystemMessages.copy, systemImage: "doc.on.doc") {
                    model.copy()
                }
                .disabled(!model.canCopy)
                .accessibilityIdentifier("system.logs.copy")
            }
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            GroupedSection {
                LogsSelectRow(
                    label: SystemMessages.serviceLabel, value: model.unit, options: SystemLogsUnit.allCases,
                    title: { $0.rawValue }, identifier: "system.logs.unit"
                ) { next in
                    Task { await model.select(unit: next) }
                }
                LogsSelectRow(
                    label: SystemMessages.timeLabel, value: model.range, options: SystemLogsRange.allCases,
                    title: { SystemLogsPresentation.rangeTitle($0) }, identifier: "system.logs.range"
                ) { next in
                    Task { await model.select(range: next) }
                }
                LogsSelectRow(
                    label: SystemMessages.levelLabel, value: model.level, options: SystemLogsLevel.allCases,
                    title: { SystemLogsPresentation.levelTitle($0) }, identifier: "system.logs.level"
                ) { next in
                    Task { await model.select(level: next) }
                }
                LogsSelectRow(
                    label: SystemMessages.linesLabel, value: model.lines,
                    options: SystemLogsPresentation.linesOptions,
                    title: { SystemLogsPresentation.linesTitle($0) }, identifier: "system.logs.lines"
                ) { next in
                    Task { await model.select(lines: next) }
                }
            }
            OneBoxCard {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    OneBoxTextField(
                        SystemMessages.keywordLabel,
                        text: Binding(
                            get: { model.keyword },
                            set: { model.keyword = $0 }),
                        placeholder: SystemMessages.keywordPlaceholder,
                        submitLabel: .search,
                        maxLength: 100,
                        identifier: "system.logs.keyword",
                        onSubmit: { Task { await model.refresh() } }
                    )
                    Toggle(
                        isOn: Binding(
                            get: { model.autoRefresh },
                            set: { model.setAutoRefresh($0) })
                    ) {
                        Text(SystemMessages.autoRefresh)
                            .font(Typography.rowTitle)
                            .foregroundStyle(.ink)
                    }
                    .tint(Token.accent)
                    .accessibilityIdentifier("system.logs.autoRefresh")
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            OneBoxCard { LoadingPlaceholder(rows: 6) }
        case .failed(let message):
            InlineAlert(title: SystemMessages.logsLoadFailureTitle, message: message) {
                Task { await model.retry() }
            }
        case .loaded(let payload):
            VStack(alignment: .leading, spacing: Spacing.md) {
                if model.refreshFailed {
                    StaleNote()
                }
                if payload.truncated {
                    StaleNote(
                        SystemMessages.logsTruncatedNote, systemImage: "scissors",
                        identifier: "system.logs.truncated")
                }
                if payload.entries.isEmpty {
                    GroupedSection {
                        EmptyHint(SystemMessages.noLogs).padding(Spacing.lg)
                    }
                    .accessibilityIdentifier("system.logs.empty")
                } else {
                    logsList(payload.entries)
                }
            }
        }
    }

    private func logsList(_ entries: [SystemLogEntry]) -> some View {
        GroupedSection {
            LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(Array(entries.enumerated()), id: \.offset) { offset, entry in
                    SystemLogLineView(entry: entry)
                        .accessibilityIdentifier("system.logs.line.\(offset)")
                }
            }
            .padding(Spacing.lg)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("system.logs.list")
    }
}

/// LogsSelectRow 是筛选条件的一行：左边是名字，右边的菜单里是当前值，点开是系统的选择菜单。
private struct LogsSelectRow<Value: Hashable>: View {
    let label: String
    let value: Value
    let options: [Value]
    let title: @MainActor (Value) -> String
    let identifier: String
    let onSelect: @MainActor (Value) -> Void

    var body: some View {
        let selection = Binding<Value>(
            get: { value },
            set: { next in onSelect(next) })
        Menu {
            Picker(label, selection: selection) {
                ForEach(options, id: \.self) { option in
                    Text(title(option)).tag(option)
                }
            }
        } label: {
            HStack(spacing: Spacing.sm) {
                Text(label)
                    .font(Typography.rowTitle)
                    .foregroundStyle(.ink)
                Spacer(minLength: Spacing.md)
                Text(title(value))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down")
                    .font(Typography.caption)
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityValue(title(value))
        .accessibilityIdentifier(identifier)
    }
}

/// SystemLogLineView 是一行日志：时间 [服务] 级别 内容；错误红、警告琥珀、其余次要色，读屏再补级别词。
private struct SystemLogLineView: View {
    let entry: SystemLogEntry

    var body: some View {
        let line = SystemLogsPresentation.line(entry)
        Text(line)
            .font(Typography.caption.monospaced())
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .accessibilityLabel(SystemLogsPresentation.levelWord(entry.level).map { "\($0)：\(line)" } ?? line)
    }

    private var color: Color {
        switch entry.level {
        case .error: Token.danger
        case .warn: Token.warning
        case .info: Token.inkSoft
        }
    }
}
