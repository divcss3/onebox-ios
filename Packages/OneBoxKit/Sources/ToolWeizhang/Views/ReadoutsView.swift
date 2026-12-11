import OneBoxDesign
import SwiftUI

/// ReadoutsView 把首帧读到的时间与位置摆在画面下面：时间在左、位置在右，和行车记录仪水印的排法一样，抬眼就能对着画面核对。
struct ReadoutsView: View {
    let result: WeizhangFrameResult

    var body: some View {
        let readouts = WeizhangPresentation.readouts(for: result)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.lg) {
                ForEach(readouts, id: \.kind) { readout in
                    ReadoutView(readout: readout, trailing: readout.kind == .place)
                        .frame(maxWidth: .infinity, alignment: readout.kind == .place ? .trailing : .leading)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(readouts, id: \.kind) { readout in
                    ReadoutView(readout: readout, trailing: false)
                }
            }
        }
    }
}

private struct ReadoutView: View {
    let readout: WeizhangPresentation.Readout
    let trailing: Bool

    private var id: String { "weizhang.new.readout.\(readout.kind == .time ? "time" : "place")" }

    private var label: some View {
        Text(readout.label)
            .foregroundStyle(.inkSoft)
    }

    @ViewBuilder
    private var value: some View {
        if readout.value.isEmpty {
            Text(WeizhangMessages.notRecognized)
                .foregroundStyle(.warning)
        } else {
            Text(readout.value)
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundStyle(.ink)
        }
    }

    var body: some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: Spacing.xs) {
            // 字放大后标签与值并排放不下：值放到标签下面，而不是在日期中间折行。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) {
                    label
                    value
                }
                VStack(alignment: trailing ? .trailing : .leading, spacing: Spacing.xs) {
                    label
                    value
                }
            }
            .font(Typography.rowDetail)
            .multilineTextAlignment(trailing ? .trailing : .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
            if readout.showsRaw {
                Text(WeizhangMessages.ocrRead(readout.raw))
                    .font(Typography.rowDetail)
                    .foregroundStyle(.inkSoft)
                    .multilineTextAlignment(trailing ? .trailing : .leading)
                    .accessibilityIdentifier("\(id).raw")
            }
        }
    }
}
