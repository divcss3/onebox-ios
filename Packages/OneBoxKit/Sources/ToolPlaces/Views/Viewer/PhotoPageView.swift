import UIKit

/// PhotoPageView 是详情页里的一页大图：一个居中裁满的 `UIImageView`。
/// 飞行与拖动时只改它的 `bounds` 与 `center`，图由 Core Animation 在渲染服务里逐帧合成，主线程不参与布局。
final class PhotoPageView: UIImageView {
    let item: MediaItem
    let position: Int
    /// onAdjust 接读屏的「调高 / 调低」：1 是下一张，-1 是上一张。
    var onAdjust: ((Int) -> Void)?
    /// loadTask 是后台取大图的任务，页被移出窗口时取消。
    var loadTask: Task<Void, Never>?
    /// pendingImage 是飞行途中才到的大图：飞完再换，免得动画中途上传纹理卡一下。
    var pendingImage: UIImage?
    /// picture 是这一页此刻拿到的图（缩略图或展示图）；缩放层盖着时 `image` 清空，换回来不丢图。
    private(set) var picture: UIImage?
    /// hidesPicture 为真时只把图从视图上摘掉、保留这一页（读屏与界面测试的元素、位置都不变）：
    /// 静止态有全屏的缩放层盖在上面时由舞台打开，免得底下露出没放大的那一张。
    var hidesPicture = false {
        didSet { syncPicture() }
    }

    init(item: MediaItem, position: Int) {
        self.item = item
        self.position = position
        super.init(image: nil)
        contentMode = .scaleAspectFill
        clipsToBounds = true
        // 手势都挂在舞台的根视图上，页自己不接触摸。
        isUserInteractionEnabled = false
        backgroundColor = ViewerPalette.placeholder
        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    /// show 换上一张图；有了真图就不再需要占位底色。
    func show(_ picture: UIImage) {
        self.picture = picture
        pendingImage = nil
        backgroundColor = .clear
        syncPicture()
    }

    private func syncPicture() {
        image = hidesPicture ? nil : picture
    }

    override func accessibilityIncrement() { onAdjust?(1) }

    override func accessibilityDecrement() { onAdjust?(-1) }
}
