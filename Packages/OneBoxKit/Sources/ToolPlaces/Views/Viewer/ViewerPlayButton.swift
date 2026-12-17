import OneBoxDesign
import UIKit

/// ViewerPlayButton 是视频封面正中的播放键：玻璃圆钮，点一下在播放与暂停之间切换。
/// 模拟数据里没有真正的视频，所以只换图标。
final class ViewerPlayButton: UIButton {
    /// zoom 是玻璃圆比一般悬浮玻璃钮（图标取 `title` 字号、四周留 12 pt、不小于 44 pt）放大的倍数，让它在封面上够显眼；
    /// 图标不跟着放大，保持 `title` 字号。
    private static let zoom: CGFloat = 1.25

    private var playing = false

    init() {
        super.init(frame: .zero)
        var configuration = UIButton.Configuration.glass()
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = ViewerPalette.ink
        // 大小由 `fitKeepingCenter` 按图标算，不让系统另加内边距。
        configuration.contentInsets = .zero
        self.configuration = configuration
        accessibilityIdentifier = "places.viewer.play"
        setPlaying(false)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: ViewerPlayButton, _) in
            button.setPlaying(button.playing)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 不使用") }

    /// setPlaying 换图标与读屏的名字；图标随动态字号缩放，所以每次都重新量一下大小。
    func setPlaying(_ playing: Bool) {
        self.playing = playing
        let pointSize = UIFontMetrics(forTextStyle: .title1).scaledValue(for: 28, compatibleWith: traitCollection)
        let symbol = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        configuration?.image = UIImage(systemName: playing ? "pause.fill" : "play.fill", withConfiguration: symbol)
        accessibilityLabel = playing ? PlacesCopy.pause : PlacesCopy.play
        fitKeepingCenter()
    }

    /// fitKeepingCenter 重新量大小并保持中心不动：舞台总是靠中心来摆它。
    /// 直径是图标较窄的一边加两侧的空隙，不小于最小点按范围，再整体放大；与一般悬浮玻璃钮同一算法（它的圆取窄的一边）。
    private func fitKeepingCenter() {
        let center = center
        let glyph = configuration?.image?.size ?? .zero
        let side = max(min(glyph.width, glyph.height) + 2 * 12, Metrics.minTapTarget) * Self.zoom
        bounds.size = CGSize(width: side, height: side)
        self.center = center
    }
}
