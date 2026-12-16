import OneBoxDesign
import SwiftUI

/// ExifCard 是详情页底部弹出的 EXIF 信息卡片，三段式：机型与文件格式、镜头与摄影风格（下面一行是像素、分辨率与文件大小）、
/// 水平均分的五项拍摄参数。点遮罩或往下拖收起，由系统的底部弹层处理。
/// 辅助功能字号下一行放不下一段文字加一枚标签，改成上下叠放，参数改成两列。
struct ExifCard: View {
    let exif: ExifInfo

    @Environment(\.dynamicTypeSize) private var typeSize

    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            row(
                exif.camera, font: .headline, tag: exif.format, textID: "places.exif.camera",
                tagID: "places.exif.format")
            VStack(alignment: .leading, spacing: Spacing.xs) {
                row(
                    PlacesFormat.lensLine(exif), font: .subheadline, tag: exif.style, textID: "places.exif.lens",
                    tagID: "places.exif.style")
                Text(PlacesFormat.resolutionLine(exif))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("places.exif.resolution")
            }
            parameters
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.top, Spacing.xl)
        .padding(.bottom, Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("places.exif")
    }

    /// row 是一段文字加右侧的胶囊小标签（文件格式、摄影风格）；放不下时标签换到文字下面。
    @ViewBuilder
    private func row(_ text: String, font: Font, tag: String, textID: String, tagID: String) -> some View {
        let label = Text(text)
            .font(font)
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(textID)
        if stacked {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                label
                ExifTag(text: tag).accessibilityIdentifier(tagID)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                label
                Spacer(minLength: Spacing.sm)
                ExifTag(text: tag).accessibilityIdentifier(tagID)
            }
        }
    }

    /// parameters 把五项拍摄参数水平均分，项与项之间一根细竖线；长曝光的快门前有一枚小月亮。
    @ViewBuilder
    private var parameters: some View {
        let items = PlacesFormat.parameters(exif)
        Group {
            if stacked {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2),
                    alignment: .leading,
                    spacing: Spacing.md
                ) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, parameter in
                        ExifParameterView(parameter: parameter)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, parameter in
                        if index > 0 {
                            Rectangle().fill(.line).frame(width: 1, height: 18)
                        }
                        ExifParameterView(parameter: parameter).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("places.exif.parameters")
    }
}

/// ExifTag 是 EXIF 卡片里的胶囊小标签：文件格式、摄影风格。
private struct ExifTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.inkSoft)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .background(.shade.opacity(0.08), in: Capsule())
    }
}

/// ExifParameterView 是一项拍摄参数：数值文字，长曝光的快门前面带一枚月亮。
private struct ExifParameterView: View {
    let parameter: ExposureParameter

    var body: some View {
        HStack(spacing: 3) {
            if let symbol = parameter.systemImage {
                Image(systemName: symbol).font(.caption2).accessibilityHidden(true)
            }
            Text(parameter.text)
                .font(.footnote.weight(.medium).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.ink)
    }
}

/// ExifSheet 是 EXIF 卡片所在的底部弹层：卡片多高弹层就多高；辅助功能字号下卡片比屏幕还高时，弹层顶到最大、里面可以滚。
/// 平时用系统的玻璃底；辅助功能字号下卡片很高、会压在照片上，透过玻璃的暗色让小字发灰，改用不透明的 `surface`。
struct ExifSheet: View {
    let exif: ExifInfo
    /// height 回报卡片的高度，由外面拿去定弹层的高度。
    @Binding var height: CGFloat

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let content = ScrollView {
            ExifCard(exif: exif)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    height = $0
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        if typeSize.isAccessibilitySize {
            content.presentationBackground(Token.surface)
        } else {
            content
        }
    }
}
