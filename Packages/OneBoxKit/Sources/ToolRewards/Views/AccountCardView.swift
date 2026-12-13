import OneBoxDesign
import SwiftUI

/// AccountCardView 是一个账号一组：邮箱与基本设置、当前积分、上次运行的结果、计划，
/// 底下是这个账号自己的三个操作：只运行它、编辑、删除，排成 `GroupedActionStrip`（一行三格，无障碍字号下各占一行）。
struct AccountCardView: View {
    let account: Account
    let presentation: AccountPresentation
    /// canRun 说「运行」能不能点：服务没连上、有任务在跑、变更没应用时都不行。
    let canRun: Bool
    /// isRemoving 为真表示正在删这个账号：删除键转圈，别的键照旧。
    let isRemoving: Bool
    let onRun: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var identifier: String { "rewards.account.\(account.index)" }

    var body: some View {
        GroupedSection {
            summary
            actions
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: 概况

    private var summary: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            header
            lines
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// header 是邮箱与基本设置在左、当前积分在右；无障碍字号下右边的积分挤不下，换到下面。
    @ViewBuilder private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                identity
                balance(alignment: .leading)
            }
        } else {
            HStack(alignment: .top, spacing: Spacing.md) {
                identity
                    .frame(maxWidth: .infinity, alignment: .leading)
                balance(alignment: .trailing)
                    .fixedSize()
            }
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(account.email)
                .font(Typography.cardTitle)
                .foregroundStyle(.ink)
                .lineLimit(2)
                .truncationMode(.middle)
                .accessibilityIdentifier("\(identifier).email")
            Text(presentation.meta)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .accessibilityIdentifier("\(identifier).meta")
        }
    }

    private func balance(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: Spacing.xs) {
            Text(presentation.balance)
                .font(Typography.title.monospacedDigit())
                .foregroundStyle(.ink)
            Text(RewardsMessages.balanceCaption)
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifier).balance")
    }

    // MARK: 状态行

    private var lines: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if presentation.missingPassword {
                Text(RewardsMessages.missingPassword)
                    .foregroundStyle(.warning)
                    .accessibilityIdentifier("\(identifier).missingPassword")
            }
            if let last = presentation.lastRun {
                lastRunLine(last)
            } else {
                Text(RewardsMessages.noRuns)
                    .accessibilityIdentifier("\(identifier).noRuns")
            }
            if !presentation.nextRun.isEmpty {
                Text(presentation.nextRun)
                    .accessibilityIdentifier("\(identifier).nextRun")
            }
            if !presentation.failedError.isEmpty {
                Text(RewardsMessages.lastError(presentation.failedError))
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("\(identifier).error")
            }
            if presentation.isPartial {
                Text(presentation.partialNote)
                    .accessibilityIdentifier("\(identifier).partialNote")
            }
            if !presentation.quietError.isEmpty {
                Text(RewardsMessages.quietErrorPrefix + presentation.quietError)
                    .accessibilityIdentifier("\(identifier).quietError")
            }
        }
        .font(Typography.rowDetail)
        .foregroundStyle(.inkSoft)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lastRunLine(_ last: AccountPresentation.LastRun) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) {
                Text(last.time)
                Text(last.gain)
                if !last.status.isEmpty { StatusBadgeView(status: last.status) }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(last.time)
                Text(last.gain)
                if !last.status.isEmpty { StatusBadgeView(status: last.status) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(identifier).lastRun")
    }

}

// MARK: 操作

extension AccountCardView {
    /// actions 是账号自己的三个操作：只运行它、编辑、删除。标准字号下是一行三格，无障碍字号下各占一行，都由 `GroupedActionStrip` 排。
    fileprivate var actions: some View {
        GroupedActionStrip([
            GroupedAction(
                id: "\(identifier).run", title: RewardsMessages.runOne, systemImage: "play.fill", isEnabled: canRun,
                accessibilityLabel: RewardsMessages.runOneLabel(account.email)
            ) { onRun() },
            GroupedAction(
                id: "\(identifier).edit", title: RewardsMessages.editOne, systemImage: "pencil",
                accessibilityLabel: RewardsMessages.editOneLabel(account.email)
            ) { onEdit() },
            GroupedAction(
                id: "\(identifier).delete", title: RewardsMessages.deleteOne, systemImage: "trash", tone: .danger,
                isLoading: isRemoving, accessibilityLabel: RewardsMessages.deleteOneLabel(account.email)
            ) { onDelete() },
        ])
    }
}
