import OneBoxDesign
import SwiftUI

/// ReportRowView 是「待提交」列表里的一张卡片：车牌与举报类型、状态、违法时间与地点、进度与失败原因，
/// 底下是三个操作：看详情、立即举报（失败了的叫重新举报）、删除。提交与删除都不能反悔，各点两下才生效：
/// 第一下按钮变成「确认」并多出一个「取消」，第二下才去做；状态与请求都在 `ReportListModel` 里。
struct ReportRowView: View {
    let report: WeizhangReport
    let model: ReportListModel

    var body: some View {
        OneBoxCard {
            VStack(alignment: .leading, spacing: 8) {
                CardHeaderView(
                    plate: report.carNum, type: report.reportTypeLabel, status: report.status.rawValue,
                    idPrefix: "weizhang.report.\(report.id)")
                Text(WeizhangPresentation.whereLine(for: report))
                    .font(.subheadline)
                    .foregroundStyle(.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("weizhang.report.\(report.id).where")
                let schedule = WeizhangPresentation.schedule(for: report)
                if !schedule.isEmpty {
                    Text(schedule)
                        .font(.subheadline)
                        .foregroundStyle(.inkSoft)
                        .accessibilityIdentifier("weizhang.report.\(report.id).schedule")
                }
                if let error = WeizhangPresentation.errorLine(for: report) {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.danger)
                        .accessibilityIdentifier("weizhang.report.\(report.id).error")
                }
                actions
                    .padding(.top, 8)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("weizhang.report.\(report.id)")
    }

    // MARK: 操作

    /// actions 放得下就一排靠右，放不下（字放得很大、「取消」「确认举报」都出来时）就一个个竖着排。
    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { buttons }
            VStack(alignment: .trailing, spacing: 4) { buttons }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var buttons: some View {
        let id = report.id
        let plate = report.carNum
        let confirming = model.confirming[id]
        let busy = model.busy[id]
        let working = busy != nil

        OneBoxButton(WeizhangMessages.viewDetail, systemImage: "eye", variant: .plain, size: .small) {
            model.showDetail(report)
        }
        .accessibilityLabel(WeizhangMessages.viewDetailLabel(plate: plate))
        .accessibilityIdentifier("weizhang.report.\(id).view")

        if WeizhangPresentation.canSubmit(report) {
            if confirming == .submit {
                OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) {
                    model.cancelConfirmation(id)
                }
                .disabled(working)
                .accessibilityLabel(WeizhangMessages.cancelSubmitLabel(plate: plate))
                .accessibilityIdentifier("weizhang.report.\(id).cancel")
            }
            let title = WeizhangPresentation.submitTitle(for: report, confirming: confirming == .submit)
            // 两步共用同一个按钮：点一下变成「确认举报」，手指仍停在它上面。
            OneBoxButton(
                title, systemImage: confirming == .submit || busy == .submit ? nil : "paperplane",
                variant: confirming == .submit ? .primary : .plain, size: .small, isLoading: busy == .submit
            ) {
                Task { await model.tapSubmit(report) }
            }
            .disabled(working)
            .accessibilityLabel(WeizhangMessages.actionLabel(title, plate: plate))
            .accessibilityIdentifier("weizhang.report.\(id).submit")
        }

        if confirming == .delete {
            OneBoxButton(WeizhangMessages.cancel, variant: .secondary, size: .small) {
                model.cancelConfirmation(id)
            }
            .disabled(working)
            .accessibilityLabel(WeizhangMessages.cancelDeleteLabel(plate: plate))
            .accessibilityIdentifier("weizhang.report.\(id).cancel")
        }
        let deleteTitle = confirming == .delete ? WeizhangMessages.confirmDelete : WeizhangMessages.delete
        OneBoxButton(
            deleteTitle, systemImage: confirming == .delete || busy == .delete ? nil : "trash",
            variant: confirming == .delete ? .danger : .plain, size: .small, isLoading: busy == .delete
        ) {
            Task { await model.tapDelete(report) }
        }
        .disabled(!WeizhangPresentation.canDelete(report) || working)
        .accessibilityLabel(WeizhangMessages.actionLabel(deleteTitle, plate: plate))
        .accessibilityIdentifier("weizhang.report.\(id).delete")
    }
}
