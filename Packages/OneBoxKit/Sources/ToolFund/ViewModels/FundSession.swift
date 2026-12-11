import Foundation
import OneBoxCore
import OneBoxDesign

/// FundSession 是基金页一次打开期间的那一组对象：持仓的视图模型、纳指 ETF 的视图模型、页面上直接做的几件事，以及交给详情页与弹层的服务。
/// 它们必须一起造一次：写成功之后「让页面重读」的闭包要指向页面真正在用的那个视图模型，
/// 外层视图重新求值时会再造一份新的，新的那份不能混进来，所以整组放进 `@State`，只认第一次造的。
/// 纳指 ETF 与持仓互不相干（行情来自公开接口、与你的账本无关），各读各的、各有各的轮询节奏，写操作之后也不用重读它。
@MainActor
final class FundSession {
    let model: FundsViewModel
    let etf: EtfViewModel
    let actions: FundActionsModel
    let services: FundServices

    init(context: ToolContext) {
        let api = LiveFundAPI(client: context.api)
        let model = FundsViewModel(api: api, history: FundHistoryModel(api: api))
        etf = EtfViewModel(api: api)
        // 弱引用：页面被换掉时视图模型照常释放，轮询跟着停。
        let reload: @MainActor () -> Void = { [weak model] in
            Task { await model?.reload() }
        }
        self.model = model
        actions = FundActionsModel(api: api, context: context, onChanged: reload)
        services = FundServices(api: api, toasts: context.toasts, reload: reload)
    }
}
