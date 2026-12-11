import OneBoxCore
import OneBoxDesign
import SwiftUI

// 基金的五个表单弹层：添加、校准、买入与卖出、定投、改名。外壳与出错滚动在 `FundFormShell`，这里只管各自的输入框。
// 数字输入用 `decimalPad`；持有收益可以是负数，十进制键盘没有负号，所以那一格用带符号的 `numbersAndPunctuation`。

struct AddFundSheet: View {
    let model: AddFundFormModel

    var body: some View {
        @Bindable var model = model
        FundFormShell(
            identifier: "fund.add", title: FundManageMessages.addFund, submitTitle: FundManageMessages.add,
            model: model
        ) {
            FormNote(text: FundManageMessages.addDescription)
            OneBoxTextField(
                FundManageMessages.codeLabel, text: $model.code, error: model.codeError, keyboard: .numberPad,
                maxLength: 6, identifier: "fund.add.code"
            )
            .id(FundFormPlace.code)
            OneBoxTextField(
                FundManageMessages.nameLabel, text: $model.name, hint: FundManageMessages.nameHint,
                error: model.nameError, maxLength: 60, identifier: "fund.add.name"
            )
            .id(FundFormPlace.name)
            OneBoxTextField(
                FundManageMessages.sharesLabel, text: $model.shares, error: model.sharesError, keyboard: .decimalPad,
                identifier: "fund.add.shares"
            )
            .id(FundFormPlace.shares)
            OneBoxTextField(
                FundManageMessages.holdingLabel, text: $model.holdingReturn, hint: FundManageMessages.holdingHint,
                error: model.holdingReturnError, keyboard: .numbersAndPunctuation, identifier: "fund.add.holding"
            )
            .id(FundFormPlace.holdingReturn)
            OneBoxTextField(
                FundManageMessages.dcaLabel, text: $model.dcaAmount, error: model.dcaError, keyboard: .decimalPad,
                identifier: "fund.add.dca"
            )
            .id(FundFormPlace.dca)
        }
    }
}

struct CalibrateSheet: View {
    let model: CalibrateFormModel

    var body: some View {
        @Bindable var model = model
        FundFormShell(
            identifier: "fund.calibrate", title: FundManageMessages.calibrate, submitTitle: FundManageMessages.save,
            model: model
        ) {
            FormNote(text: FundManageMessages.calibrateDescription)
            OneBoxTextField(
                FundManageMessages.sharesLabel, text: $model.shares, error: model.sharesError, keyboard: .decimalPad,
                identifier: "fund.calibrate.shares"
            )
            .id(FundFormPlace.shares)
            OneBoxTextField(
                FundManageMessages.holdingLabel, text: $model.holdingReturn, error: model.holdingError,
                keyboard: .numbersAndPunctuation, identifier: "fund.calibrate.holding"
            )
            .id(FundFormPlace.holdingReturn)
        }
    }
}

struct DcaSheet: View {
    let model: DcaFormModel

    var body: some View {
        @Bindable var model = model
        FundFormShell(
            identifier: "fund.dca", title: FundManageMessages.dca, submitTitle: FundManageMessages.save,
            model: model
        ) {
            FormNote(text: FundManageMessages.dcaDescription)
            OneBoxTextField(
                FundManageMessages.dcaLabel, text: $model.amount, error: model.amountError, keyboard: .decimalPad,
                identifier: "fund.dca.amount"
            )
            .id(FundFormPlace.dca)
        }
    }
}

struct RenameSheet: View {
    let model: RenameFormModel

    var body: some View {
        @Bindable var model = model
        FundFormShell(
            identifier: "fund.rename", title: FundManageMessages.rename, submitTitle: FundManageMessages.save,
            model: model
        ) {
            OneBoxTextField(
                FundManageMessages.nameLabel, text: $model.name, error: model.nameError, maxLength: 60,
                identifier: "fund.rename.name"
            )
            .id(FundFormPlace.name)
        }
    }
}

struct TradeSheet: View {
    let model: TradeFormModel

    var body: some View {
        @Bindable var model = model
        FundFormShell(
            identifier: "fund.trade", title: FundManageMessages.trade, submitTitle: FundManageMessages.submit,
            model: model
        ) {
            SegmentedChoice(
                label: FundManageMessages.sideLabel, options: TradeSide.allCases, selection: $model.side,
                title: \.title, identifier: "fund.trade.side")
            switch model.side {
            case .buy:
                OneBoxTextField(
                    FundManageMessages.amountLabel, text: $model.amount, error: model.amountError,
                    keyboard: .decimalPad, identifier: "fund.trade.amount"
                )
                .id(FundFormPlace.amount)
            case .sell:
                OneBoxTextField(
                    FundManageMessages.sellSharesLabel, text: $model.sellShares, error: model.sharesError,
                    keyboard: .decimalPad, identifier: "fund.trade.shares"
                )
                .disabled(model.sellAll)
                .opacity(model.sellAll ? 0.5 : 1)
                .id(FundFormPlace.shares)
                Toggle(isOn: $model.sellAll) {
                    Text(FundManageMessages.sellAll)
                        .foregroundStyle(.ink)
                }
                .tint(Token.accent)
                .frame(minHeight: Metrics.minTapTarget)
                .accessibilityIdentifier("fund.trade.all")
            }
            OneBoxTextField(
                FundManageMessages.dateLabel, text: $model.date, hint: FundManageMessages.dateHint,
                error: model.dateError, keyboard: .numbersAndPunctuation, maxLength: 10,
                identifier: "fund.trade.date"
            )
            .id(FundFormPlace.date)
        }
    }
}
