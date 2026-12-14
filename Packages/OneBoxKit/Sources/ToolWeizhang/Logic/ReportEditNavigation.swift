import Foundation

/// ReportEditNavigation 管「详情 → 编辑」的纯状态：何时能编辑、关掉详情后何时该弹出编辑表单。
public enum ReportEditNavigation {
    /// canEdit 说这条举报能不能改：只有待提交与失败可以，提交中与已提交的不行。
    public static func canEdit(_ report: WeizhangReport) -> Bool {
        report.status == .scheduled || report.status == .failed
    }

    /// consumePendingEdit 在详情弹层真正消失之后调用：若用户在关之前点了「编辑」，就交出那条举报的编号并清空待办。
    public static func consumePendingEdit(pendingID: inout Int?) -> Int? {
        defer { pendingID = nil }
        return pendingID
    }
}