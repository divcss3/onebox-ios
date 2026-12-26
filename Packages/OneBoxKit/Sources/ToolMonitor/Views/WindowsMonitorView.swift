import OneBoxCore
import OneBoxDesign
import SwiftUI

/// WindowsMonitorContent 是切到「Windows · 主力机」标签后的整页：状态胶囊、连接说明、概览、趋势与环境能耗。
/// 电源在导航栏右侧；读不到的读数会保留最后一份并变淡，从没上报过时写引导。
struct WindowsMonitorContent: View {
    let model: WindowsViewModel
    let macosModel: MacosViewModel
    let meterAPI: any MeterAPI
    let caseAPI: any CaseAPI
    @State private var metric: MetricId = .cpu
    @State private var specsOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            let status = model.status
            let snapshot = status?.snapshot
            let online = status?.online == true && snapshot != nil
            let pill = WindowsPresentation.pill(status)
            let tone = WindowsPresentation.pillTone(status, everConnected: model.everConnected)

            MacosManagerView(status: status, model: macosModel)

            if status != nil {
                if snapshot != nil {
                    WindowsMachinePillView(pill: pill, tone: tone) { specsOpen = true }
                } else {
                    WindowsStatusPillView(pill: pill, tone: tone)
                }
            }

            if !model.failure.isEmpty {
                InlineAlert(
                    title: status == nil ? WindowsMessages.loadFailureTitle : WindowsMessages.refreshFailureTitle,
                    message: WindowsMessages.retryNote(model.failure)
                ) {
                    Task { await model.refresh() }
                }
            }

            if let status, let notice = WindowsPresentation.channelNotice(status) {
                OneBoxCard {
                    Text(notice)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("monitor.windows.channel")
            }

            if let notice = WindowsPresentation.offlineNotice(status) {
                StaleNote(notice, systemImage: "wifi.exclamationmark", identifier: "monitor.windows.offline")
            }

            if status == nil, model.failure.isEmpty {
                MonitorPlaceholder()
            }

            if let status, let snapshot {
                if let note = WindowsPresentation.staleNote(status) {
                    StaleNote(note, identifier: "monitor.stale")
                }
                overview(snapshot: snapshot, online: online)
                TrendSectionView(model: model, metric: $metric)
                EnvironmentSectionView(meterAPI: meterAPI, caseAPI: caseAPI, device: .windows)
                    .id(MeterDevice.windows)
            } else if status != nil {
                neverReported
                EnvironmentSectionView(meterAPI: meterAPI, caseAPI: caseAPI, device: .windows)
                    .id(MeterDevice.windows)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $specsOpen) {
            SpecsSheetView(
                title: WindowsMessages.specsTitle, rows: WindowsPresentation.specs(model.status),
                identifierPrefix: "monitor.specs.row.")
        }
    }

    private func overview(snapshot: Snapshot, online: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                GroupedHeader(MonitorMessages.overviewTitle)
                    .accessibilityIdentifier("monitor.overviewHeader")
                Spacer(minLength: Spacing.sm)
                if online {
                    LiveBadgeView(isLive: model.range == .live)
                } else {
                    Text(WindowsMessages.lastReading)
                        .font(Typography.rowDetail.weight(.medium))
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("monitor.windows.lastReading")
                }
            }
            OverviewSectionView(snapshot: snapshot, metric: $metric)
        }
        .opacity(online ? 1 : 0.6)
    }

    private var neverReported: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(WindowsMessages.neverTitle)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
                Text(WindowsMessages.neverBody)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.windows.never")
    }
}

/// WindowsMachinePillView 是顶部可点的状态胶囊：点开「Windows 规格」。
private struct WindowsMachinePillView: View {
    let pill: String
    let tone: NoteTone
    let open: @MainActor () -> Void

    var body: some View {
        Button {
            open()
        } label: {
            HStack(alignment: .center, spacing: Spacing.sm) {
                Circle()
                    .fill(tone.color)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(pill)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Typography.caption.weight(.medium))
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: Metrics.minTapTarget)
            .background(.surface, in: .rect(cornerRadius: Radius.control))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(Token.shade.opacity(0.08))
            }
            .contentShape(.rect(cornerRadius: Radius.control))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WindowsMessages.specsLabel(pill))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("monitor.machine")
    }
}

/// WindowsStatusPillView 是还没收到过 Windows 上报时的状态行：只写「主力机 · 尚未连接」，点不开规格。
private struct WindowsStatusPillView: View {
    let pill: String
    let tone: NoteTone

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Circle()
                .fill(tone.color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(pill)
                .font(Typography.rowTitle.weight(.medium))
                .foregroundStyle(.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: Metrics.minTapTarget)
        .background(.surface, in: .rect(cornerRadius: Radius.control))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                .strokeBorder(Token.shade.opacity(0.08))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitor.windows.status")
    }
}
