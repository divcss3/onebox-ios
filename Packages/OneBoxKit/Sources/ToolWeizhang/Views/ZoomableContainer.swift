import OneBoxDesign
import SwiftUI

/// ZoomableContainer 让里面的图可以放大查看：双指捏合、双击放大与复原，放大之后一根手指拖动平移。
/// 看举报的截图原图靠它：要放大才看得清车牌上的字（Web 是在新标签页里打开原图，由浏览器放大）。
/// 没放大时不装拖动手势，上下拖动照常是弹层的收起手势；放大了才由它接管。
/// 它把里面的内容当作一张图交给读屏软件：名字由调用方给，倍数是它的值，上下滑动调倍数。
struct ZoomableContainer<Content: View>: View {
    let label: String
    let identifier: String
    /// onZoomChange 在「是否放大」变化时回报：横向翻页的容器据此停用翻页，放大的图只平移、不翻到别的截图。
    var onZoomChange: ((Bool) -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @State private var zoom = ZoomState()
    /// pinchStart 与 panStart 是一次手势开始时的倍数与平移：手势给的是「相对开始时」的量，
    /// 而倍数与平移也会被双击、读屏的调整改掉，所以起点要在每次手势开始时现取，不能存着上一次的结果。
    @State private var pinchStart: Double?
    @State private var panStart: CGSize?
    @State private var size = CGSize.zero

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 变换放在里面一层、裁剪放在外面一层：放大之后的图要被框住，不能盖到弹层的标题栏上。
        ZStack {
            content()
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
        .contentShape(.rect)
        .clipped()
        .gesture(pinch)
        .gesture(pan, isEnabled: zoom.isZoomed)
        .onTapGesture(count: 2) {
            withAnimation(reduceMotion ? nil : Motion.standard()) { zoom.toggle(in: size) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((zoom.scale * 100).rounded()))%")
        .accessibilityAddTraits(.isImage)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: zoom.setScale(zoom.scale + 1, in: size)
            case .decrement: zoom.setScale(zoom.scale - 1, in: size)
            @unknown default: break
            }
        }
        .accessibilityIdentifier(identifier)
        .onChange(of: zoom.isZoomed) { _, zoomed in onZoomChange?(zoomed) }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? zoom.scale
                pinchStart = start
                zoom.setScale(start * value.magnification, in: size)
            }
            .onEnded { _ in pinchStart = nil }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                let start = panStart ?? zoom.offset
                panStart = start
                zoom.setOffset(
                    CGSize(
                        width: start.width + value.translation.width, height: start.height + value.translation.height),
                    in: size)
            }
            .onEnded { _ in panStart = nil }
    }
}
