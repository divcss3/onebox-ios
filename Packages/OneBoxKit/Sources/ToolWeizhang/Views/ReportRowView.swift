import OneBoxDesign
import SwiftUI

/// ReportRowView 是「待提交」列表里的一组：车牌与举报类型、状态、违法时间与地点、进度与失败原因，
/// 底下是通栏的一排操作：看详情、立即举报（失败了的叫重新举报）、删除。提交与删除都不能反悔，各点两下才生效：
/// 第一下那一格变成加粗的「确认」并多出一格「取消」，第二下才去做；状态与请求都在 `ReportListModel` 里。
struct ReportRowView: View {
    let report: WeizhangReport
    let model: ReportListModel

    var body: some View {
        GroupedSection {
            summary
            GroupedActionStrip(actions)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.report.\(report.id)")
    }

    // MARK: 概况

    private var summary: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            CardHeaderView(
                plate: report.carNum, type: report.reportTypeLabel, status: report.status.rawValue,
                idPrefix: "weizhang.report.\(report.id)")
            Text(WeizhangPresentation.whereLine(for: report))
                .font(Typography.rowDetail)
                .foregroundStyle(.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("weizhang.report.\(report.id).where")
            let schedule = WeizhangPresentation.schedule(for: report)
            if !schedule.isEmpty {
                Text(schedule)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .accessibilityIdentifier("weizhang.report.\(report.id).schedule")
            }
            if let error = WeizhangPresentation.errorLine(for: report) {
                Text(error)
                    .font(Typography.rowDetail)
                    .foregroundStyle(.danger)
                    .accessibilityIdentifier("weizhang.report.\(report.id).error")
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 操作

    /// actions 的顺序是：详情、（确认提交时的取消）、提交、（确认删除时的取消）、删除。
    /// 确认的那一步不带图标、字加粗，让手指还停在原处就能认出这一格变了；有一项在处理时其余的都点不了（详情除外）。
    private var actions: [GroupedAction] {
        let id = report.id
        let plate = report.carNum
        let confirming = model.confirming[id]
        let busy = model.busy[id]
        let working = busy != nil
        let prefix = "weizhang.report.\(id)"

        var list = [
            GroupedAction(
                id: "\(prefix).view", title: WeizhangMessages.viewDetail, systemImage: "eye",
                accessibilityLabel: WeizhangMessages.viewDetailLabel(plate: plate)
            ) { model.showDetail(report) }
        ]

        if WeizhangPresentation.canSubmit(report) {
            if confirming == .submit {
                list.append(
                    GroupedAction(
                        id: "\(prefix).cancel", title: WeizhangMessages.cancel, isEnabled: !working,
                        accessibilityLabel: WeizhangMessages.cancelSubmitLabel(plate: plate)
                    ) { model.cancelConfirmation(id) })
            }
            let title = WeizhangPresentation.submitTitle(for: report, confirming: confirming == .submit)
            list.append(
                GroupedAction(
                    id: "\(prefix).submit", title: title,
                    systemImage: confirming == .submit || busy == .submit ? nil : "paperplane",
                    isEmphasized: confirming == .submit, isLoading: busy == .submit, isEnabled: !working,
                    accessibilityLabel: WeizhangMessages.actionLabel(title, plate: plate)
                ) { Task { await model.tapSubmit(report) } })
        }

        if confirming == .delete {
            list.append(
                GroupedAction(
                    id: "\(prefix).cancel", title: WeizhangMessages.cancel, isEnabled: !working,
                    accessibilityLabel: WeizhangMessages.cancelDeleteLabel(plate: plate)
                ) { model.cancelConfirmation(id) })
        }
        let deleteTitle = confirming == .delete ? WeizhangMessages.confirmDelete : WeizhangMessages.delete
        list.append(
            GroupedAction(
                id: "\(prefix).delete", title: deleteTitle,
                systemImage: confirming == .delete || busy == .delete ? nil : "trash", tone: .danger,
                isEmphasized: confirming == .delete, isLoading: busy == .delete,
                isEnabled: WeizhangPresentation.canDelete(report) && !working,
                accessibilityLabel: WeizhangMessages.actionLabel(deleteTitle, plate: plate)
            ) { Task { await model.tapDelete(report) } })
        return list
    }
}
