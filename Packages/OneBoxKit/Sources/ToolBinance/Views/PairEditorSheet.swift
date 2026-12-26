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
    private let originalSymbol: String?

    init(pair: BinancePair?) {
        if let pair {
            editing = true
            originalSymbol = pair.symbol
            symbol = Self.baseSymbol(pair.symbol)
            qty = Self.text(pair.qty)
            offset = Self.text(pair.offset)
            spread = Self.text(pair.spread)
        } else {
            editing = false
            originalSymbol = nil
            symbol = ""
            qty = "1"
            offset = "0.05"
            spread = "5"
        }
    }

    /// fullSymbol 是接口里用的完整合约名：输入框只填币种，右侧固定显示 USDT 后缀。
    var fullSymbol: String {
        if let originalSymbol { return originalSymbol }
        return Self.fullSymbol(symbol)
    }

    func writeBody() -> BinancePairWrite? {
        guard let qty = Double(qty), let offset = Double(offset), let spread = Double(spread) else {
            failure = "请填写有效的数字"
            return nil
        }
        let sym = fullSymbol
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

    /// baseSymbol 去掉末尾的 USDT，避免编辑已有交易对时输入框里再显示一遍后缀。
    private static func baseSymbol(_ value: String) -> String {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if text.hasSuffix("USDT") { text.removeLast(4) }
        return text
    }

    private static func fullSymbol(_ value: String) -> String {
        let base = baseSymbol(value)
        return base.isEmpty ? "" : base + "USDT"
    }
}

/// PairEditorSheet 是编辑或添加交易对的弹层。
struct PairEditorSheet: View {
    @Bindable var draft: PairEditorDraft
    let busy: Bool
    let onCancel: @MainActor @Sendable () -> Void
    let onSave: @MainActor @Sendable () -> Void
    let onDelete: @MainActor @Sendable () -> Void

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
                        BinanceMessages.pairSymbol, text: $draft.symbol,
                        unit: BinanceMessages.usdt, disabled: draft.editing, id: "symbol",
                        keyboard: .asciiCapable, capitalization: .characters)
                    field(
                        BinanceMessages.defaultQty, text: $draft.qty,
                        unit: BinanceMessages.lots, id: "qty")
                    field(
                        BinanceMessages.closeOffset, text: $draft.offset,
                        unit: BinanceMessages.usdt, id: "offset")
                    field(
                        BinanceMessages.targetSpread, text: $draft.spread,
                        unit: BinanceMessages.percent, id: "spread")
                    actions
                }
                .padding(Spacing.lg)
            }
            .background(Token.canvas)
            .navigationTitle(
                draft.editing
                    ? BinanceMessages.editPairTitle(BinanceFormat.pairName(draft.fullSymbol))
                    : BinanceMessages.addPair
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
        _ label: String, text: Binding<String>, unit: String?, disabled: Bool = false,
        id: String, keyboard: UIKeyboardType = .decimalPad,
        capitalization: TextInputAutocapitalization = .never
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label).font(Typography.rowTitle)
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
