import Testing
import UIKit

@testable import ToolPlaces

/// 详情页的 UIKit 舞台里不依赖窗口的部分：颜色取自 Token。
@MainActor
struct ViewerStageTests {
    private func rgb(_ color: UIColor, _ style: UIUserInterfaceStyle) -> [Int] {
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue].map { Int(($0 * 255).rounded()) }
    }

    @Test("舞台的背景取自 Token.canvas：浅色是浅灰、深色是黑，随系统外观实时变")
    func backdropFollowsTheAppearance() {
        #expect(rgb(ViewerPalette.backdrop, .light) == [0xf5, 0xf5, 0xf7])
        #expect(rgb(ViewerPalette.backdrop, .dark) == [0, 0, 0])
    }

    @Test("沉浸态的遮罩取自 Token.scrim，深浅色下都是纯黑")
    func scrimIsPureBlack() {
        #expect(rgb(ViewerPalette.scrim, .light) == [0, 0, 0])
        #expect(rgb(ViewerPalette.scrim, .dark) == [0, 0, 0])
    }
}
