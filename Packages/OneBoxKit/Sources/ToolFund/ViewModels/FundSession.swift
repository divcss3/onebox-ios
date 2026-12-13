import Foundation
import OneBoxCore
import OneBoxDesign

/// FundSession 是基金页一次打开期间的那一组对象：持仓的视图模型、页面上直接做的几件事，以及交给详情页与弹层的服务。
@MainActor
final class FundSession {
    let model: FundsViewModel
    let actions: FundActionsModel
    let services: FundServices

    init(context: ToolContext) {
        let api = LiveFundAPI(client: context.api)
        let model = FundsViewModel(api: api, history: FundHistoryModel(api: api))
        let reload: @MainActor () -> Void = { [weak model] in
            Task { await model?.reload() }
        }
        self.model = model
        actions = FundActionsModel(api: api, context: context, onChanged: reload)
        services = FundServices(api: api, toasts: context.toasts, reload: reload)
    }
}
