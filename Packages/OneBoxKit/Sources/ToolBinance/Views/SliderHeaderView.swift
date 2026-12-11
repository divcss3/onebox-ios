import OneBoxDesign
import SwiftUI

/// SliderHeaderView 是滑块上方的一行：左边是它动的是什么，右边是读数。字号放大后两样放不下，改成上下排。
struct SliderHeaderView<Reading: View>: View {
    let title: String
    let reading: Reading

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(title: String, @ViewBuilder reading: () -> Reading) {
        self.title = title
        self.reading = reading()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                titleText
                readingText.multilineTextAlignment(.leading)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                titleText
                Spacer(minLength: Spacing.sm)
                readingText.multilineTextAlignment(.trailing)
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(Typography.rowDetail.weight(.medium))
            .foregroundStyle(.ink)
    }

    private var readingText: some View {
        reading
            .font(Typography.rowDetail)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
    }
}
