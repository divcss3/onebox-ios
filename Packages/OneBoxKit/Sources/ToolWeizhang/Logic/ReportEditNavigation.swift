import Foundation

/// ReportEditNavigation 管「详情 → 编辑」的纯状态：哪些举报能改。
public enum ReportEditNavigation {
    /// canEdit 说这条举报能不能改：只有待提交与失败可以，提交中与已提交的不行。
    public static func canEdit(_ report: WeizhangReport) -> Bool {
        report.status == .scheduled || report.status == .failed
    }
}
