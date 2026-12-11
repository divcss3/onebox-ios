import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ProcessSectionView 是折叠的「进程」：收起时进程表不在视图里，也就不轮询。
/// 每次请求都要让服务器扫一遍 `/proc`，没人看就不该扫。
struct ProcessSectionView: View {
    let api: any ProcessAPI

    var body: some View {
        OneBoxCard {
            DisclosureSection(identifier: "monitor.processes") { _ in
                Text(MonitorMessages.processesTitle)
                    .font(Typography.cardTitle)
                    .foregroundStyle(.ink)
            } content: {
                ProcessListView(api: api)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("monitor.processesCard")
    }
}

/// ProcessListView 是展开后的内容：概要、搜索框、排序，以及按条件排好的进程。
/// 它出现时才造视图模型并开始轮询；折叠或离开页面时视图模型随之释放，轮询跟着停。
private struct ProcessListView: View {
    @State private var model: ProcessViewModel

    init(api: any ProcessAPI) {
        _model = State(initialValue: ProcessViewModel(api: api))
    }

    private var query: Binding<String> {
        Binding(get: { model.query }, set: { model.setQuery($0) })
    }

    private var sort: Binding<ProcessSort> {
        Binding(get: { model.sort }, set: { model.setSort($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if let list = model.list {
                Text(MonitorPresentation.processSummary(list))
                    .font(Typography.rowDetail.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("monitor.processes.summary")
            }
            OneBoxTextField(
                MonitorMessages.processSearchLabel, text: query, placeholder: MonitorMessages.processSearchPlaceholder,
                keyboard: .webSearch, submitLabel: .search, maxLength: ProcessViewModel.maxQueryLength,
                identifier: "monitor.processes.search")
            sortPicker
            failureView
            listView
            if let list = model.list, let note = MonitorPresentation.processTruncatedNote(list) {
                Text(note)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("monitor.processes.truncated")
            }
        }
        // 只在看得见的时候干活：服务器监控的标签被切走或 App 进了后台就歇着。
        .onToolRunning(start: { model.start() }, pause: { model.pause() }, resume: { model.resume() })
    }

    private var sortPicker: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(MonitorMessages.processSortLabel)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityHidden(true)
            SegmentedChoice(
                label: MonitorMessages.processSortAccessibility, options: ProcessSort.allCases, selection: sort,
                title: \.label, identifier: "monitor.processes.sort")
        }
    }

    @ViewBuilder private var failureView: some View {
        if !model.failure.isEmpty {
            InlineAlert(
                title: MonitorMessages.processFailureTitle,
                message: model.loadedAt.map {
                    MonitorMessages.processStale(reason: model.failure, at: Format.clock($0))
                } ?? model.failure
            ) {
                Task { await model.refresh() }
            }
        }
    }

    @ViewBuilder private var listView: some View {
        if let list = model.list {
            if list.processes.isEmpty {
                EmptyHint(MonitorMessages.processEmpty)
                    .accessibilityIdentifier("monitor.processes.empty")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(MonitorPresentation.processRows(list).enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider() }
                        ProcessRowView(row: row)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("monitor.processes.list")
            }
        } else if model.failure.isEmpty {
            LoadingPlaceholder(rows: 3)
        }
    }
}

/// ProcessRowView 是一个进程：名字与 CPU 一行，PID、用户、状态与内存各占一小行。
/// 名字可以很长（命令路径）：最多两行，其余省略；没有空格的路径也要能在任意处断行。
private struct ProcessRowView: View {
    let row: ProcessRow

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                Text(row.name)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Spacer(minLength: Spacing.sm)
                Text(row.cpu)
                    .font(Typography.rowTitle.monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(1)
            }
            // 用 verbatim：带数字的插值会按本地习惯写成「1,650」，PID 不该有千位分隔符。
            Text(verbatim: "\(MonitorMessages.sortPid) \(row.pid) · \(row.user) · \(row.state)")
                .font(Typography.note)
                .foregroundStyle(.inkSoft)
            Text(verbatim: "\(MonitorMessages.sortMem) \(row.mem) · \(MonitorMessages.processRss) \(row.rss)")
                .font(Typography.note.monospacedDigit())
                .foregroundStyle(.inkSoft)
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.process.\(row.pid)")
    }
}
