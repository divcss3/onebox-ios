// AVPlayer 与 AVPlayerLayer 还没标 Sendable；这里的一切都只在主线程上用。
@preconcurrency import AVFoundation
import UIKit

/// PlacesPlayerContainerView 把一个 `AVPlayer` 的画面显示出来：图层本身就是 `AVPlayerLayer`，随视图一起缩放，
/// 不用手动跟着改它的尺寸。缩放与飞回网格时改的是这个视图的 bounds 与 center，画面按比例裁满网格里的那一格。
final class PlacesPlayerContainerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { unsafeDowncast(layer, to: AVPlayerLayer.self) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspectFill
        clipsToBounds = true
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }
}
