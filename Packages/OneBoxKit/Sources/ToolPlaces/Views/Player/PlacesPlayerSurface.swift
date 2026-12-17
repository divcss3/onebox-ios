// AVPlayer 与 AVPlayerLayer 还没标 Sendable；这里的一切都只在主线程上用。
@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// PlacesPlayerSurface 把一个 `AVPlayer` 的画面显示出来：只有画面，没有系统自带的播放控件——
/// 进度条要和搜索命中的蓝色片段放在一起，由「地点」自己摆。
struct PlacesPlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlacesPlayerContainerView {
        let view = PlacesPlayerContainerView()
        view.playerLayer.player = player
        // 按比例缩进框里：竖拍的视频两边留黑边，不拉伸变形。
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: PlacesPlayerContainerView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }
}

/// PlacesPlayerContainerView 的图层本身就是 `AVPlayerLayer`，随视图一起缩放，不用手动跟着改它的尺寸。
final class PlacesPlayerContainerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { unsafeDowncast(layer, to: AVPlayerLayer.self) }
}
