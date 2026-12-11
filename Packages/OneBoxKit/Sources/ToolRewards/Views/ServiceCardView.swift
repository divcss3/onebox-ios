import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ServiceCardView 是页面顶上的服务一组：服务此刻在做什么、脚本版本与新版本提示、有没有待应用的账号变更，
/// 下面是整行的操作——有待应用的变更时先是「应用变更」，然后是「立即运行」，任务在跑时最后是红色的「停止」。
/// 定时运行是紧跟着的另一组（`ScheduleSectionView`）。
struct ServiceCardView: View {
    let model: RewardsViewModel
    let overview: Overview

    @ScaledMetric(relativeTo: .title2) private var dotSize = 10.0

    private var headline: ServiceHeadline {
        RewardsPresentation.headline(overview.service, restarting: model.restarting)
    }

    /// showsStop 只在任务在跑或在启动时出现：停止中再点没有意义。
    private var showsStop: Bool { overview.service.state == .running || overview.service.state == .starting }

    var body: some View {
        GroupedSection {
            status
            if model.isPending { applyRow }
            runRow
            if showsStop { stopRow }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rewards.serviceCard")
    }

    // MARK: 状态

    private var status: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            headlineBlock
            if model.isPending { pendingNote }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headlineBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Circle()
                    .fill(headline.tone.dotColor)
                    .frame(width: dotSize, height: dotSize)
                    .accessibilityHidden(true)
                Text(headline.text)
                    .font(Typography.title)
                    .foregroundStyle(.ink)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("rewards.headline")
            let detail = RewardsPresentation.detail(overview.service)
            if !detail.isEmpty {
                Text(detail)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("rewards.detail")
            }
            if overview.installed { releaseBlock }
            let progress = RewardsPresentation.progress(overview.run)
            if !progress.isEmpty {
                Text(progress)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("rewards.progress")
            }
        }
    }

    /// releaseBlock 是版本提示：有新版本时是一个点得开的链接（只指向脚本自己的仓库），其余是一句话，检测时间放在旁边。
    private var releaseBlock: some View {
        let line = RewardsPresentation.releaseLine(overview.release)
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    releaseText(line)
                    releaseChecked(line)
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    releaseText(line)
                    releaseChecked(line)
                }
            }
            if !line.error.isEmpty {
                Text(line.error)
                    .font(Typography.note)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("rewards.release.error")
            }
        }
    }

    @ViewBuilder private func releaseText(_ line: ReleaseLine) -> some View {
        switch line.mode {
        case .update:
            if let link = line.link {
                Link(destination: link) {
                    Text(line.text)
                        .font(Typography.rowDetail.weight(.medium))
                        .foregroundStyle(.warning)
                        .underline()
                }
                .accessibilityIdentifier("rewards.release.link")
            } else {
                Text(line.text)
                    .font(Typography.rowDetail.weight(.medium))
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("rewards.release.badge")
            }
        case .current:
            Text(line.text)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkMuted)
                .accessibilityIdentifier("rewards.release.ok")
        case .latestOnly:
            Text(line.text)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("rewards.release.latest")
        case .pending:
            Text(line.text)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("rewards.release.pending")
        }
    }

    @ViewBuilder private func releaseChecked(_ line: ReleaseLine) -> some View {
        if !line.checked.isEmpty {
            Text(line.checked)
                .font(Typography.note)
                .foregroundStyle(.inkMuted)
                .accessibilityIdentifier("rewards.release.checked")
        }
    }

    private var pendingNote: some View {
        StaleNote(
            RewardsPresentation.pendingNote(canApply: model.canApply),
            systemImage: "exclamationmark.arrow.triangle.2.circlepath", identifier: "rewards.pending")
    }

    // MARK: 操作

    private var applyRow: some View {
        GroupedButtonRow(
            RewardsMessages.apply, systemImage: "arrow.triangle.2.circlepath", isLoading: model.busy == .apply
        ) {
            Task { await model.apply() }
        }
        .disabled(model.busy != nil || !model.canApply)
        .accessibilityIdentifier("rewards.apply")
    }

    private var runRow: some View {
        GroupedButtonRow(RewardsMessages.runNow, systemImage: "play.fill", isLoading: model.busy == .run) {
            Task { await model.run() }
        }
        .disabled(model.busy != nil || !model.canRun)
        .accessibilityIdentifier("rewards.run")
    }

    private var stopRow: some View {
        GroupedButtonRow(RewardsMessages.stop, systemImage: "stop.fill", tone: .danger, isLoading: model.busy == .stop)
        {
            Task { await model.stopRun() }
        }
        .disabled(model.busy != nil)
        .accessibilityIdentifier("rewards.stop")
    }
}
