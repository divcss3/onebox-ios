import OneBoxCore
import OneBoxDesign
import SwiftUI

/// FundRoute 是持仓页推入详情页的路由值：只带基金编号，详情页每次从视图模型里取最新的那一份，
/// 写操作之后重读到的数据直接显示出来；这只基金不在持仓里了，详情页就说明一句。
struct FundRoute: Hashable {
    let id: Int
}

/// FundSheet 是基金页上会弹出的各个弹层；`Identifiable` 让 `.sheet(item:)` 每次新开都是一个新的弹层（输入框回到初始值）。
enum FundSheet: Identifiable {
    case add(AddFundFormModel)
    case calibrate(CalibrateFormModel)
    case trade(TradeFormModel)
    case dca(DcaFormModel)
    case rename(RenameFormModel)
    case transactions(TransactionsModel)

    var id: UUID {
        switch self {
        case .add(let model): model.id
        case .calibrate(let model): model.id
        case .trade(let model): model.id
        case .dca(let model): model.id
        case .rename(let model): model.id
        case .transactions(let model): model.id
        }
    }
}

/// FundSheetView 按种类摆出对应的弹层，并给每种定停靠高度：输入框少的（校准、定投、改名）先停在半屏、可以拉到全屏；
/// 表单长的（添加基金、买入·卖出）与流水列表直接全屏，键盘升起之后半屏放不下它们。
struct FundSheetView: View {
    let sheet: FundSheet

    var body: some View {
        switch sheet {
        case .add(let model): AddFundSheet(model: model).sheetDetents()
        case .calibrate(let model): CalibrateSheet(model: model).sheetDetents([.medium, .large])
        case .trade(let model): TradeSheet(model: model).sheetDetents()
        case .dca(let model): DcaSheet(model: model).sheetDetents([.medium, .large])
        case .rename(let model): RenameSheet(model: model).sheetDetents([.medium, .large])
        case .transactions(let model): TransactionsSheet(model: model).sheetDetents()
        }
    }
}

/// FundServices 是持仓页交给详情页与各个弹层的一组东西：做写操作的接口、提示，以及写成功之后让页面重读持仓的办法。
/// 弹层的状态对象都从这里造，页面与详情页就不用各自记着该给它们传什么。
struct FundServices {
    let api: any FundTransactionsAPI & FundManageAPI
    let toasts: ToastCenter
    /// reload 在写成功之后让页面重读（持仓、汇总，以及以后同页的别的读数），不等它读完。
    let reload: @MainActor () -> Void

    @MainActor
    func makeAdd() -> FundSheet {
        .add(AddFundFormModel(api: api, toasts: toasts, onSaved: reload))
    }

    @MainActor
    func makeCalibrate(_ fund: Fund) -> FundSheet {
        .calibrate(CalibrateFormModel(fund: fund, api: api, toasts: toasts, onSaved: reload))
    }

    @MainActor
    func makeTrade(_ fund: Fund, today: String) -> FundSheet {
        .trade(TradeFormModel(fund: fund, today: today, api: api, toasts: toasts, onSaved: reload))
    }

    @MainActor
    func makeDca(_ fund: Fund) -> FundSheet {
        .dca(DcaFormModel(fund: fund, api: api, toasts: toasts, onSaved: reload))
    }

    @MainActor
    func makeRename(_ fund: Fund) -> FundSheet {
        .rename(RenameFormModel(fund: fund, api: api, toasts: toasts, onSaved: reload))
    }

    @MainActor
    func makeTransactions(_ fund: Fund) -> FundSheet {
        .transactions(
            TransactionsModel(fundID: fund.id, reader: api, writer: api, toasts: toasts, onChanged: reload))
    }
}
