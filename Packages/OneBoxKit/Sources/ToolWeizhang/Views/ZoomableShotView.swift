import OneBoxDesign
import SwiftUI
import UIKit

/// ZoomableShotView 是弹层里放大看的一张截图原图。
/// 图片仍经登录凭据从服务器取（与 `RemoteImage` 共用内存缓存），但捏合、双击、放大后的平移都交给 UIKit 的 `UIScrollView`：
/// 拖动时不再每帧改 SwiftUI 状态重写整棵视图树，只由滚动视图自己移动画面，真机上才跟手。
/// 没放大时不接管单指拖动：左右滑动照常翻页，上下拖动照常是弹层的收起手势；放大后才由它平移并停用翻页。
/// 整张图对读屏软件仍是一个可调节的图片控件，名字与倍数和原来一样。
struct ZoomableShotView: View {
    let path: String
    let label: String
    let identifier: String
    let onZoomChange: (Bool) -> Void

    @Environment(\.toolContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    @State private var phase = LoadPhase.loading
    @State private var percent = 100
    @State private var handle = ZoomScrollHandle()

    private enum LoadPhase {
        case loading
        case loaded(UIImage)
        case failed
    }

    var body: some View {
        ZStack {
            switch phase {
            case .loaded(let image):
                ZoomImageScrollRepresentable(
                    image: image, handle: handle, onZoomChange: onZoomChange,
                    onScaleChange: { percent = Int(($0 * 100).rounded()) })
            case .loading:
                placeholder
            case .failed:
                placeholder
                Image(systemName: "photo")
                    .foregroundStyle(.inkMuted)
                    .accessibilityLabel("图片加载失败")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: path) { await load() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(percent)%")
        .accessibilityAddTraits(.isImage)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: handle.step(by: 1)
            case .decrement: handle.step(by: -1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier(identifier)
    }

    /// placeholder 的淡底浓度与 `RemoteImage` 的占位一致：浅色 5%、深色 12%。
    private var placeholder: some View {
        Token.shade.opacity(colorScheme == .dark ? 0.12 : 0.05)
    }

    private func load() async {
        guard let context else {
            phase = .failed
            return
        }
        phase = .loading
        if let image = await context.images.image(at: path, using: context.api) {
            phase = .loaded(image)
        } else if !Task.isCancelled {
            phase = .failed
        }
    }
}

/// ZoomScrollHandle 是 SwiftUI 一侧通向 UIKit 缩放视图的一根线：读屏的上下调节要命令它改倍数。
@MainActor
final class ZoomScrollHandle {
    weak var view: ZoomImageScrollView?

    func step(by delta: Double) {
        view?.stepZoom(by: delta)
    }
}

/// ZoomImageScrollRepresentable 把 `ZoomImageScrollView` 放进 SwiftUI。
private struct ZoomImageScrollRepresentable: UIViewRepresentable {
    let image: UIImage
    let handle: ZoomScrollHandle
    let onZoomChange: (Bool) -> Void
    let onScaleChange: (Double) -> Void

    func makeUIView(context: Context) -> ZoomImageScrollView {
        let view = ZoomImageScrollView()
        view.onZoomChange = onZoomChange
        view.onScaleChange = onScaleChange
        handle.view = view
        view.setImage(image)
        return view
    }

    func updateUIView(_ view: ZoomImageScrollView, context: Context) {
        view.onZoomChange = onZoomChange
        view.onScaleChange = onScaleChange
        handle.view = view
        view.setImage(image)
    }
}

/// ZoomImageScrollView 是只做图片缩放的 `UIScrollView`：捏合、放大后平移、到边回弹与居中都用系统自带的缩放，
/// 不自己算倍数与偏移。与「地点」的 `ViewerZoomScrollView` 同一套做法，只是它管的是整页截图。
final class ZoomImageScrollView: UIScrollView, UIScrollViewDelegate {
    var onZoomChange: ((Bool) -> Void)?
    var onScaleChange: ((Double) -> Void)?

    private let imageView = UIImageView()
    /// restSize 是 1 倍时内容（整页）的大小，也是判断滚动视图尺寸变了的依据。
    private var restSize = CGSize.zero
    private var lastZoomed = false
    private var lastReportedScale = 1.0

    init() {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = CGFloat(ZoomState.maxScale)
        bouncesZoom = true
        bounces = false
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        delaysContentTouches = false
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = false
        imageView.isAccessibilityElement = false
        addSubview(imageView)
        // 没放大时单指拖动归外面的翻页与弹层收起，放大后 syncZoomState 再打开自己的平移。
        panGestureRecognizer.isEnabled = false
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    /// setImage 换上要显示的图；图换了就回到 1 倍。
    func setImage(_ image: UIImage?) {
        guard imageView.image !== image else { return }
        let hadImage = imageView.image != nil
        imageView.image = image
        if hadImage { resetZoom() }
    }

    /// stepZoom 是读屏的上下调节：一次改一倍，夹在 1 到上限之间。
    func stepZoom(by delta: Double) {
        zoom(to: ZoomState.stepped(Double(zoomScale), by: delta))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        if bounds.size != restSize {
            restSize = bounds.size
            resetForRestSize()
        } else {
            centerContent()
        }
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContent()
        syncZoomState()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        if !ZoomState.isZoomed(Double(scale)) { contentOffset = .zero }
        centerContent()
        syncZoomState()
        reportScale(Double(scale))
    }

    // MARK: 私有

    @objc private func handleDoubleTap() {
        zoom(to: ZoomState.doubleTapTarget(from: Double(zoomScale)))
    }

    /// zoom 双击与读屏调节直接到位：立刻改缩放，让外面的翻页开关与无障碍倍数同一步更新，不等动画结束。
    /// 放大的图居中显示（与原来从中心放大一样），复原时滚回原点。
    private func zoom(to target: Double) {
        setZoomScale(CGFloat(target), animated: false)
        if ZoomState.isZoomed(target) {
            centerOffset()
        } else {
            contentOffset = .zero
        }
        centerContent()
        syncZoomState()
        reportScale(target)
    }

    /// centerOffset 把放大后的可见区摆到内容正中：程序改倍数不像捏合那样带着手指焦点，不设会停在左上角。
    private func centerOffset() {
        let size = contentSize
        contentOffset = CGPoint(
            x: max((size.width - bounds.width) * 0.5, 0), y: max((size.height - bounds.height) * 0.5, 0))
    }

    /// resetForRestSize 在整页尺寸变了（首次布局、弹层变宽）时把内容铺满整页并回到 1 倍。
    private func resetForRestSize() {
        if zoomScale != minimumZoomScale { setZoomScale(minimumZoomScale, animated: false) }
        imageView.transform = .identity
        imageView.frame = CGRect(origin: .zero, size: restSize)
        contentSize = restSize
        contentOffset = .zero
        centerContent()
        syncZoomState()
        reportScale(1)
    }

    private func resetZoom() {
        setZoomScale(minimumZoomScale, animated: false)
        contentOffset = .zero
        centerContent()
        syncZoomState()
        reportScale(1)
    }

    /// centerContent 在内容比屏幕小时把它摆在正中，放大后按内容大小摆正，滚动范围才正好盖住内容。
    private func centerContent() {
        let size = contentSize
        guard bounds.width > 0, bounds.height > 0, size.width > 0, size.height > 0 else { return }
        let offsetX = max((bounds.width - size.width) * 0.5, 0)
        let offsetY = max((bounds.height - size.height) * 0.5, 0)
        imageView.center = CGPoint(x: size.width * 0.5 + offsetX, y: size.height * 0.5 + offsetY)
    }

    /// syncZoomState 按此刻是否放大开关自己的平移，并在状态变了时通知外面（停用或恢复横向翻页）。
    private func syncZoomState() {
        let zoomed = ZoomState.isZoomed(Double(zoomScale))
        if zoomed != lastZoomed {
            lastZoomed = zoomed
            onZoomChange?(zoomed)
        }
        if panGestureRecognizer.isEnabled != zoomed {
            panGestureRecognizer.isEnabled = zoomed
        }
    }

    /// reportScale 把倍数报给无障碍值：缩放结束、双击与读屏调节时各报一次，不在捏合的每一帧都改 SwiftUI 状态。
    private func reportScale(_ value: Double) {
        guard abs(value - lastReportedScale) > 0.001 else { return }
        lastReportedScale = value
        onScaleChange?(value)
    }
}
