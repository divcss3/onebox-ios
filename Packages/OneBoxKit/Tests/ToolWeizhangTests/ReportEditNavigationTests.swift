import Testing

@testable import ToolWeizhang

struct ReportEditNavigationTests {
    @Test("只有待提交与失败可以编辑")
    func canEditStatuses() {
        #expect(ReportEditNavigation.canEdit(sampleReport(status: .scheduled)))
        #expect(ReportEditNavigation.canEdit(sampleReport(status: .failed)))
        #expect(!ReportEditNavigation.canEdit(sampleReport(status: .submitting)))
        #expect(!ReportEditNavigation.canEdit(sampleReport(status: .submitted)))
    }

    @Test("consumePendingEdit 交出编号并清空待办")
    func consumesPendingEdit() {
        var pending: Int? = 3
        #expect(ReportEditNavigation.consumePendingEdit(pendingID: &pending) == 3)
        #expect(pending == nil)
        pending = nil
        #expect(ReportEditNavigation.consumePendingEdit(pendingID: &pending) == nil)
    }

    @Test("formState 从举报带出七个字段")
    func formStateFromReport() {
        let report = detailReport(description: "补充", locateAddr: "广东省深圳市南山区")
        let form = ReportEditModel.formState(from: report)
        #expect(form.illegalTime == report.illegalTime)
        #expect(form.carNum == report.carNum)
        #expect(form.locateAddr == report.locateAddr)
        #expect(form.description == report.description)
    }
}