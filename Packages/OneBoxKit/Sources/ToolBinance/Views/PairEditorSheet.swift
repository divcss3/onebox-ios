import OneBoxDesign
import SwiftUI

/// PairEditorDraft 是编辑或添加交易对的表单草稿。
@MainActor @Observable
final class PairEditorDraft: Identifiable {
    /// id 区分每一次打开的表单，弹层靠它认出「还是刚才那一份」。
    nonisolated let id = UUID()
    var symbol: String
    var qty: String
    var offset: String
    var spread: String
    var failure = ""
    var deleteArmed = false

    let editing: Bool

    init(pair: BinancePair?) {
        if let pair {
            editing = true
            symbol = pair.symbol
            qty = Self.text(pair.qty)
            offset = Self.text(pair.offset)
            spread = Self.text(pair.spread)
        } else {
            editing = false
            symbol = ""
            qty = "10"
            offset = "1"
            spread = "1"
        }
    }

    func writeBody() -> BinancePairWrite? {
        guard let qty = Double(qty), let offset = Double(offset), let spread = Double(spread) else {
            failure = "请填写有效的数字"
            return nil
        }
        let sym = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        guard !sym.isEmpty else {
            failure = "请填写交易对名称"
            return nil
        }
        return BinancePairWrite(symbol: sym, qty: qty, offset: offset, spread: spread)
    }

    func patchBody() -> BinancePairPatch? {
        guard let qty = Double(qty), let offset = Double(offset), let spread = Double(spread) else {
            failure = "请填写有效的数字"
            return nil
        }
        return BinancePairPatch(qty: qty, offset: offset, spread: spread)
    }

    private static func text(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : "\(value)"
    }
}

/// PairEditorSheet 是编辑或添加交易对的弹层。
struct PairEditorSheet: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var draft: PairEditorDraft
    let busy: Bool
    let onCancel: () -> Void
    let onSave: () -> Void
    let onDelete: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if !draft.failure.isEmpty {
                        Text(draft.failure)
                            .font(Typography.rowDetail)
                            .foregroundStyle(.danger)
                            .accessibilityIdentifier("binance.pair.editor.error")
                    }
                    field(
                        BinanceMessages.pairSymbol, hint: nil, text: $draft.symbol,
                        unit: nil, disabled: draft.editing, id: "symbol",
                        keyboard: .asciiCapable, capitalization: .characters)
                    field(
                        BinanceMessages.defaultQty, hint: BinanceMessages.defaultQtyHint, text: $draft.qty,
                        unit: BinanceMessages.lots, id: "qty")
                    field(
                        BinanceMessages.closeOffset, hint: BinanceMessages.closeOffsetHint, text: $draft.offset,
                        unit: BinanceMessages.usdt, id: "offset")
                    field(
                        BinanceMessages.targetSpread, hint: BinanceMessages.targetSpreadHint, text: $draft.spread,
                        unit: BinanceMessages.percent, id: "spread")
                    actions
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(
                draft.editing ? BinanceMessages.editPairTitle(draft.symbol) : BinanceMessages.addPair
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !draft.editing {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(BinanceMessages.cancel, action: onCancel)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(draft.editing ? "binance.pair.editor.sheet.edit" : "binance.pair.editor.sheet.add")
        .sheetDetents()
    }

    @ViewBuilder private var actions: some View {
        if draft.editing {
            HStack(spacing: Spacing.md) {
                OneBoxButton(
                    draft.deleteArmed ? BinanceMessages.confirmDelete : BinanceMessages.deletePair,
                    variant: .danger, isLoading: busy, fullWidth: true
                ) {
                    if draft.deleteArmed { onDelete() } else { draft.deleteArmed = true }
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                OneBoxButton(BinanceMessages.savePair, variant: .primary, isLoading: busy, fullWidth: true) {
                    onSave()
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .accessibilityIdentifier("binance.pair.editor.submit")
            }
        } else {
            HStack(spacing: Spacing.md) {
                OneBoxButton(BinanceMessages.cancel, variant: .secondary, fullWidth: true, action: onCancel)
                    .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                OneBoxButton(BinanceMessages.add, variant: .primary, isLoading: busy, fullWidth: true) {
                    onSave()
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .accessibilityIdentifier("binance.pair.editor.submit")
            }
        }
    }

    private func field(
        _ label: String, hint: String?, text: Binding<String>, unit: String?, disabled: Bool = false,
        id: String, keyboard: UIKeyboardType = .decimalPad,
        capitalization: TextInputAutocapitalization = .never
    ) -> some View {
        // 辅助功能字号下说明放在标签下面：并排会把两边都挤成一字一行。
        let stacked = typeSize.isAccessibilitySize
        let heading =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            heading {
                Text(label).font(Typography.rowTitle)
                if !stacked { Spacer(minLength: Spacing.sm) }
                if let hint {
                    Text(hint).font(Typography.caption).foregroundStyle(.inkSoft)
                }
            }
            OneBoxTextField(
                label, text: text, keyboard: keyboard, autocapitalization: capitalization, showsLabel: false,
                identifier: "binance.pair.editor.\(id)",
                suffix: {
                    if let unit {
                        Text(unit)
                            .font(Typography.caption)
                            .foregroundStyle(.inkSoft)
                    }
                }
            )
            .disabled(disabled)
        }
    }
}
