import OneBoxDesign
import SwiftUI

/// ViewerScrubber 是详情页底部的缩略图滑动条：当前这张稍大、两边多留一点空隙，像从条里被抬了出来；
/// 左右拖动条，上面的大图跟着换；点任意一张直接跳过去。
struct ViewerScrubber: View {
    let items: [MediaItem]
    let index: Int
    /// select 回报要换到第几张；`animated` 为假表示手指正拖着条，大图要立刻跟着换，不做滑动动画。
    let select: (_ index: Int, _ animated: Bool) -> Void

    @State private var centerID: String?
    @State private var dragging = false
    @State private var width: CGFloat = 402

    private let normal = CGSize(width: 28, height: 40)
    private let current = CGSize(width: 44, height: 56)
    private let spacing: CGFloat = 3
    /// currentGap 是当前这张两侧多出来的空隙。
    private let currentGap: CGFloat = 7

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: spacing) {
                ForEach(Array(items.enumerated()), id: \.element.id) { position, item in
                    cell(item, position: position)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centerID, anchor: .center)
        .contentMargins(.horizontal, max(0, (width - current.width) / 2), for: .scrollContent)
        .frame(height: current.height + Spacing.sm)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        .onScrollPhaseChange { _, phase in
            dragging = phase == .tracking || phase == .interacting || phase == .decelerating
        }
        .onChange(of: centerID) { _, id in
            // 只有手指在拖（或惯性滑行）时才把条的位置当作用户的选择；程序让它滚到当前这张时，路过的每一张都不算。
            guard dragging, let id, let position = items.firstIndex(where: { $0.id == id }), position != index else {
                return
            }
            select(position, false)
        }
        .onChange(of: index) { _, position in
            guard items.indices.contains(position), centerID != items[position].id else { return }
            withAnimation(.snappy(duration: 0.3)) { centerID = items[position].id }
        }
        .onAppear {
            if items.indices.contains(index) { centerID = items[index].id }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("places.viewer.scrubber")
    }

    private func cell(_ item: MediaItem, position: Int) -> some View {
        let isCurrent = position == index
        let size = isCurrent ? current : normal
        return Button {
            select(position, true)
        } label: {
            MockPhotoView(item, quality: .tiny)
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: Radius.thumb / 2, style: .continuous))
                .padding(.horizontal, isCurrent ? currentGap : 0)
                .animation(.snappy(duration: 0.28), value: isCurrent)
        }
        .buttonStyle(.plain)
        .id(item.id)
        .accessibilityLabel("\(position + 1) / \(items.count)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("places.viewer.thumb.\(position)")
    }
}
