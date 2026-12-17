import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ExifCard 是详情页底部弹出的 EXIF 信息卡片，三段式：机型与文件格式、镜头（下面一行是像素、分辨率与文件大小）、
/// 水平均分的五项拍摄参数。设备没写的段落整段不画，参数行里没写的那一格写「—」。点遮罩或往下拖收起，由系统的底部弹层处理。
/// 辅助功能字号下一行放不下一段文字加一枚标签，改成上下叠放，参数改成两列。
struct ExifCard: View {
    let exif: ExifInfo

    @Environment(\.dynamicTypeSize) private var typeSize

    private var stacked: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let lens = PlacesFormat.lensLine(exif)
        let resolution = PlacesFormat.resolutionLine(exif)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            row(
                exif.camera.isEmpty ? PlacesCopy.unknownCamera : exif.camera, font: .headline, tag: exif.format,
                textID: "places.exif.camera", tagID: "places.exif.format")
            if lens != nil || resolution != nil {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    if let lens {
                        Text(lens)
                            .font(.subheadline)
                            .foregroundStyle(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("places.exif.lens")
                    }
                    if let resolution {
                        Text(resolution)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("places.exif.resolution")
                    }
                }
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

    /// row 是一段文字加右侧的胶囊小标签（文件格式）；放不下时标签换到文字下面，没有标签就只有文字。
    @ViewBuilder
    private func row(_ text: String, font: Font, tag: String, textID: String, tagID: String) -> some View {
        let label = Text(text)
            .font(font)
            .foregroundStyle(.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(textID)
        if tag.isEmpty {
            label
        } else if stacked {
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

    /// parameters 把五项拍摄参数水平均分，项与项之间一根细竖线；长曝光的快门前有一枚小月亮。五项都没有时整行不画。
    @ViewBuilder
    private var parameters: some View {
        let items = PlacesFormat.parameters(exif)
        if !items.isEmpty {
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
}

/// ExifTag 是 EXIF 卡片里的胶囊小标签：文件格式。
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

/// ExifSheet 是 EXIF 卡片所在的底部弹层：打开时才向服务器要这一张的读数（读过的记在内存里），要的时候显示一个转圈，
/// 读不出来显示原因与「重试」。卡片多高弹层就多高；辅助功能字号下卡片比屏幕还高时，弹层顶到最大、里面可以滚。
/// 平时用系统的玻璃底；辅助功能字号下卡片很高、会压在照片上，透过玻璃的暗色让小字发灰，改用不透明的 `surface`。
struct ExifSheet: View {
    let item: MediaItem
    /// height 回报卡片的高度，由外面拿去定弹层的高度。
    @Binding var height: CGFloat

    @Environment(PlacesModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var phase = Phase.loading
    /// attempt 每点一次「重试」加一：`.task(id:)` 据此重新读取。
    @State private var attempt = 0

    private enum Phase {
        case loading
        case failed(String)
        case ready(ExifInfo)
    }

    /// loadingHeight 是读取期间弹层的高度：够放下一个转圈。
    private static let loadingHeight: CGFloat = 140

    var body: some View {
        let content = ScrollView {
            sheetBody
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    height = $0
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .task(id: attempt) { await load() }
        if typeSize.isAccessibilitySize {
            content.presentationBackground(Token.surface)
        } else {
            content
        }
    }

    @ViewBuilder private var sheetBody: some View {
        switch phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .frame(height: Self.loadingHeight)
                .accessibilityIdentifier("places.exif.loading")
        case .failed(let message):
            InlineAlert(title: PlacesCopy.infoFailureTitle, message: message) { attempt += 1 }
                .padding(Spacing.xl)
                .accessibilityIdentifier("places.exif.failure")
        case .ready(let exif):
            ExifCard(exif: exif)
        }
    }

    private func load() async {
        phase = .loading
        do {
            let exif = try await model.info(for: item)
            guard !Task.isCancelled else { return }
            phase = .ready(exif)
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            phase = .failed(describeError(error))
        }
    }
}
