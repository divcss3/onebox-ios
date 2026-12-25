import OneBoxCore
import OneBoxDesign
import SwiftUI

/// ShotGridView 是已截下的几张违章画面，对应 Web `VideoPanel.vue` 里那一排三个格子：
/// 截了的显示缩略图（点开放大）、下面写取自视频的哪一刻并带删除按钮，还没截的是一个虚线框，写着第几张。
struct ShotGridView: View {
    let shots: [ReportShot]
    let slotCount: Int
    let onEnlarge: (ReportShot) -> Void
    let onDelete: (ReportShot) -> Void

    var body: some View {
        // 格子数量由服务器的启动信息决定；固定宽度的三列在手机上刚好，字再大也只是底下的一行改成上下排。
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md, alignment: .top), count: 3),
            spacing: Spacing.md
        ) {
            ForEach(0..<slotCount, id: \.self) { index in
                slot(number: index + 1, shot: index < shots.count ? shots[index] : nil)
            }
        }
        .accessibilityIdentifier("weizhang.new.shots")
    }

    @ViewBuilder
    private func slot(number: Int, shot: ReportShot?) -> some View {
        if let shot {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button {
                    onEnlarge(shot)
                } label: {
                    ShotImage(id: shot.id, jpeg: shot.jpeg, maxPixel: 480)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: Radius.control))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(Token.shade.opacity(0.08), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(WeizhangMessages.shotEnlarge(number))
                .accessibilityIdentifier("weizhang.new.shot.\(number)")
                footer(number: number, shot: shot)
            }
        } else {
            // 底是一块透明的 16:9：文字自己撑不出这个比例，框得靠一块能随提议变大的视图来定。
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    // 字放大后三格并排放不下「第 3 张」：宁可缩小一点，也不截成「第…」。
                    Text(WeizhangMessages.shotEmpty(number))
                        .font(Typography.rowDetail)
                        .foregroundStyle(.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, Spacing.xs)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .strokeBorder(Token.inkMuted, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(WeizhangMessages.shotEmpty(number))
                .accessibilityIdentifier("weizhang.new.shotSlot.\(number)")
        }
    }

    /// footer 是缩略图下面的一行：取自视频的哪一刻，和删除按钮。字放大后两样并排放不下，就上下排。
    private func footer(number: Int, shot: ReportShot) -> some View {
        let time = Text(WeizhangFormat.videoTime(shot.time))
            .font(Typography.rowDetail)
            .monospacedDigit()
            .foregroundStyle(.inkSoft)
        let delete = Button {
            onDelete(shot)
        } label: {
            Image(systemName: "trash")
                .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Token.link)
        .accessibilityLabel(WeizhangMessages.shotDelete(number))
        .accessibilityIdentifier("weizhang.new.shot.\(number).delete")
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                time
                Spacer(minLength: 0)
                delete
            }
            VStack(alignment: .leading, spacing: 0) {
                time
                delete
            }
        }
    }
}

/// ShotImage 显示一张截图：先在后台缩成缩略图再摆上去，没解出来之前是一块淡底。
struct ShotImage: View {
    /// id 是这张截图的编号：格子按位置复用，删掉前一张之后后一张会顶上来，要靠它认出换了图。
    let id: Int
    let jpeg: Data
    let maxPixel: Int
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Token.shade.opacity(0.06)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            }
        }
        .task(id: id) {
            image = await ImageThumbnail.make(from: jpeg, maxPixel: maxPixel)
        }
        .accessibilityHidden(true)
    }
}
