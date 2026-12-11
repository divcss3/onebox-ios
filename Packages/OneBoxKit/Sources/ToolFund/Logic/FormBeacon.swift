import Foundation

/// Beacon 是表单给界面的一个「请看这里」的信号：出错之后界面据此滚到出错的地方。
/// 手机上表单比屏幕长，键盘一升起更短，错误写在看不见的位置等于没写；Web 页面没有这个问题，所以这是 iOS 独有的行为。
/// 每次发出的都是新值（`serial` 递增）：同一个错误连着出现两次，界面也要再滚一次，用错误文字或布尔值做触发就做不到。
struct Beacon<Place: Hashable & Sendable>: Equatable, Sendable {
    let place: Place
    let serial: Int
}

/// FundFormPlace 是基金表单里出错时要让人看到的地方：每种输入框一个，另有一个是提交失败的提示。
enum FundFormPlace: Hashable, Sendable {
    case code, name, shares, holdingReturn, dca, amount, date, failure
}
