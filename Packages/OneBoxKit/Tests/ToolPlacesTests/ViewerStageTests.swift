import Testing
import UIKit

@testable import ToolPlaces

/// 详情页的 UIKit 舞台里不依赖窗口的部分：颜色取自 Token、打开前照片备好的次序。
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

    @Test("打开前至少备好网格那一档，来不及等的大图留在后台继续画")
    func prepareGuaranteesTheGridTier() async {
        let store = MockPhotoStore()
        let item = Fixed.library().items[0]
        #expect(store.cached(item, .grid) == nil)
        await store.prepareForViewer(item, timeout: .zero)
        #expect(store.bestCached(item, upTo: .full) != nil, "网格那一档必须在打开前画好，否则飞出去的是一块空底色")
    }

    @Test("等得起的话连详情用的大图也备好，打开时就不用再换图")
    func prepareWaitsForTheFullTierWhenItCan() async {
        let store = MockPhotoStore()
        let item = Fixed.library().items[1]
        await store.prepareForViewer(item, timeout: .seconds(10))
        #expect(store.cached(item, .full) != nil)
    }

    @Test("大图早已在缓存里时立刻返回，不再多画")
    func prepareReturnsImmediatelyWhenCached() async {
        let store = MockPhotoStore()
        let item = Fixed.library().items[2]
        _ = await store.image(item, .full)
        let before = store.cached(item, .full)
        await store.prepareForViewer(item, timeout: .zero)
        #expect(store.cached(item, .full) === before)
    }
}
