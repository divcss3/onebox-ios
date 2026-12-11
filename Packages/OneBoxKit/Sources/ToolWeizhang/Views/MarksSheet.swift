import OneBoxDesign
import SwiftUI

/// MarksSheet 是「打点记录」弹层：上面是「设备蓝牙」（外壳装了蓝牙能力才有），下面是云服务里存着的打点列表。
/// 每次打开都重新读：关着的时候也会有新的打点；弹层关掉时设备的连接一并断开，设备同一时刻只接一个连接。
struct MarksSheet: View {
    let api: any WeizhangMarksAPI

    @State private var list: MarksListModel
    @State private var device: MarksDeviceModel?
    @Environment(\.weizhangDevice) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init(api: any WeizhangMarksAPI) {
        self.api = api
        _list = State(initialValue: MarksListModel(api: api))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(WeizhangMessages.marksDescription)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                    if let device { MarksDeviceView(model: device) }
                    listSection
                }
                .padding(16)
            }
            .background(Token.canvas)
            .navigationTitle(WeizhangMessages.marksTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(WeizhangMessages.close) { dismiss() }
                        .accessibilityIdentifier("weizhang.marks.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.marks")
        .task {
            if device == nil, let services {
                let next = MarksDeviceModel(services: services, api: api)
                let listModel = list
                next.onReported = { [weak listModel] in Task { await listModel?.load() } }
                device = next
            }
            await list.load()
        }
        .onDisappear {
            list.close()
            let current = device
            Task { await current?.shutdown() }
        }
    }

    // MARK: 云服务里的列表

    private var listSection: some View {
        let retry: @MainActor () -> Void = { Task { await list.retry() } }
        return LoadStateView(
            list.state, failureTitle: WeizhangMessages.marksLoadFailureTitle, refreshFailed: list.refreshFailed,
            retry: retry
        ) { marks in
            VStack(alignment: .leading, spacing: 12) {
                if let notice = list.notice {
                    MarksNoticeView(notice: notice, identifier: "weizhang.marks.notice")
                }
                OneBoxCard(padded: false) {
                    VStack(spacing: 0) {
                        header(count: marks.count)
                        if list.confirmingClear { confirmBar(count: marks.count) }
                        if marks.isEmpty {
                            Divider()
                            EmptyHint(WeizhangMessages.marksEmpty)
                                .padding(16)
                                .accessibilityIdentifier("weizhang.marks.empty")
                        } else {
                            ForEach(marks) { mark in
                                Divider()
                                row(mark)
                            }
                        }
                    }
                }
            }
        }
    }

    private func header(count: Int) -> some View {
        HStack(spacing: 8) {
            Text(WeizhangMessages.marksCount(count))
                .font(.subheadline)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("weizhang.marks.count")
            Spacer(minLength: 0)
            OneBoxButton(WeizhangMessages.marksRefresh, variant: .plain, size: .small, isLoading: list.refreshing) {
                Task { await list.load() }
            }
            .accessibilityIdentifier("weizhang.marks.refresh")
            if list.canClear, !list.confirmingClear {
                OneBoxButton(WeizhangMessages.marksClear, variant: .secondary, size: .small) {
                    list.confirmingClear = true
                }
                .disabled(list.busyID != 0)
                .accessibilityIdentifier("weizhang.marks.clear")
            }
        }
        .padding(16)
    }

    private func confirmBar(count: Int) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) {
                list.confirmingClear = false
            }
            .disabled(list.clearing)
            .accessibilityIdentifier("weizhang.marks.clearCancel")
            OneBoxButton(
                WeizhangMessages.marksConfirmClear(count), variant: .dangerSolid, size: .small, isLoading: list.clearing
            ) {
                Task { await list.clearAll() }
            }
            .accessibilityIdentifier("weizhang.marks.clearConfirm")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    /// row 在字放得很大时把删除按钮排到时间下面：并排的话，时间只剩半行宽。
    private func row(_ mark: WeizhangMark) -> some View {
        let time = WeizhangFormat.markTime(epochMs: mark.epochMs)
        let timeText = MarkTimeText(time: time)
            .font(.body.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("weizhang.mark.\(mark.id).time")
        let deleteButton = OneBoxButton(
            WeizhangMessages.delete, systemImage: "trash", variant: .plain, size: .small,
            isLoading: list.busyID == mark.id
        ) {
            Task { await list.remove(mark) }
        }
        .disabled(list.busyID != 0 || list.clearing)
        .accessibilityLabel(WeizhangMessages.marksDeleteLabel(time))
        .accessibilityIdentifier("weizhang.mark.\(mark.id).delete")
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    timeText
                    deleteButton
                }
            } else {
                HStack(spacing: 12) {
                    timeText
                    deleteButton
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// MarksNoticeView 是弹层里的一行提示，颜色表示性质：成功、有保留、失败。
struct MarksNoticeView: View {
    let notice: MarksNotice
    let identifier: String

    var body: some View {
        Text(notice.text)
            .font(.subheadline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
    }

    private var color: Color {
        switch notice.kind {
        case .ok: Color.success
        case .warn: Color.warning
        case .error: Color.danger
        }
    }
}
