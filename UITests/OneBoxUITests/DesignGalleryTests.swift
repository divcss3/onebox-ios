import XCTest

/// 设计系统陈列页的界面测试：浅色、深色、最大字号各翻一遍整页并逐屏截图，再截两个要点一下才看得到的状态（提示、两步确认的确认态）。
/// 截图是给人看的（`node scripts/ios.mjs screenshots`），所以每一屏都留成附件；断言只守「页面起得来、翻得到底、点得动」。
final class DesignGalleryTests: XCTestCase {
    /// maxPages 是翻页的上限：最大字号下页面最长，翻不到底就说明有东西坏了，而不是无限翻下去。
    private let maxPages = 30

    private enum Appearance: String {
        case light
        case dark
        case xl
    }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testWalkGalleryLight() {
        walkGallery(.light)
    }

    @MainActor
    func testWalkGalleryDark() {
        walkGallery(.dark)
    }

    @MainActor
    func testWalkGalleryAccessibilityXL() {
        walkGallery(.xl)
    }

    @MainActor
    func testTwoStepButtonShowsConfirmThenCancels() {
        let app = launchGallery(.light)
        let start = app.buttons["重启服务器"]
        reveal(start, in: app)
        start.tap()
        XCTAssertTrue(app.buttons["确认重启"].waitForExistence(timeout: 5), "第一次点击应当进入确认态")
        XCTAssertTrue(app.buttons["取消"].exists, "确认态里应当多出「取消」")
        attachScreenshot("twostep-armed-light")

        app.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["重启服务器"].waitForExistence(timeout: 5), "取消后应当复原")
        XCTAssertFalse(app.buttons["确认重启"].exists)
    }

    @MainActor
    func testToastsStackAndDismiss() {
        let app = launchGallery(.light)
        let success = app.buttons["成功提示"]
        // 提示会盖在屏幕底部，按钮要先翻到离底部足够远的地方，不然后两个按钮被第一条提示挡住。
        reveal(success, in: app, clearOfToasts: true)
        success.tap()
        app.buttons["信息提示"].tap()
        app.buttons["错误提示"].tap()
        let errorToast = app.descendants(matching: .any)["toast.error"]
        let appeared = errorToast.waitForExistence(timeout: 5)
        attachScreenshot("toasts-light")
        XCTAssertTrue(appeared, "点了「错误提示」应当出现错误提示\n\(app.debugDescription)")
        XCTAssertTrue(app.descendants(matching: .any)["toast.success"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["toast.info"].exists)

        app.buttons.matching(identifier: "toast.dismiss").firstMatch.tap()
        XCTAssertEqual(app.buttons.matching(identifier: "toast.dismiss").count, 2, "点叉应当只关掉那一条")
    }

    @MainActor
    func testButtonsMeetTheMinimumTapTarget() {
        let app = launchGallery(.light)
        for title in ["主要按钮", "次要按钮", "小号按钮"] {
            let button = app.buttons[title]
            reveal(button, in: app)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, "「\(title)」的高度不到 44 pt：\(button.frame)")
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, "「\(title)」的宽度不到 44 pt：\(button.frame)")
        }
    }

    @MainActor
    func testGroupedRowsAreTappableAndMeetTheMinimumTapTarget() {
        let app = launchGallery(.light)
        let tapRow = app.buttons["gallery.row.tap"]
        reveal(tapRow, in: app, clearOfToasts: true)
        XCTAssertGreaterThanOrEqual(tapRow.frame.height, 44, "分组里的行不到 44 pt 高：\(tapRow.frame)")
        tapRow.tap()
        XCTAssertTrue(app.descendants(matching: .any)["toast.info"].waitForExistence(timeout: 5), "点整行应当有反应")

        let dangerRow = app.buttons["gallery.row.danger"]
        reveal(dangerRow, in: app, clearOfToasts: true)
        XCTAssertGreaterThanOrEqual(dangerRow.frame.height, 44)
        attachScreenshot("grouped-rows-light")
    }

    @MainActor
    func testGroupedToggleRowFlipsTheSwitch() {
        let app = launchGallery(.light)
        let toggle = app.switches["gallery.toggle"]
        reveal(toggle, in: app, clearOfToasts: true)
        XCTAssertEqual(toggle.value as? String, "1")
        // 开关在行的最右边：点它所在的位置，而不是整行的正中。
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        let flipped = NSPredicate(format: "value == %@", "0")
        expectation(for: flipped, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }

    // MARK: 辅助

    @MainActor
    private func launchGallery(_ appearance: Appearance) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-OneBoxOpenTool", "__gallery"]
        switch appearance {
        case .light:
            app.launchArguments += ["-OneBoxColorScheme", "light"]
        case .dark:
            app.launchArguments += ["-OneBoxColorScheme", "dark"]
        case .xl:
            app.launchArguments += [
                "-OneBoxColorScheme", "light", "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityXL",
            ]
        }
        app.launch()
        XCTAssertTrue(app.staticTexts["设计系统"].waitForExistence(timeout: 10), "启动后应当看到陈列页")
        return app
    }

    /// walkGallery 从页首一屏一屏翻到页尾标记，每屏截一张。
    @MainActor
    private func walkGallery(_ appearance: Appearance) {
        let app = launchGallery(appearance)
        let end = app.staticTexts["gallery.end"]
        for page in 1...maxPages {
            attachScreenshot("gallery-\(appearance.rawValue)-\(page)")
            if end.exists && end.isHittable { return }
            scrollDown(app)
        }
        XCTFail("翻了 \(maxPages) 屏还没到页尾")
    }

    /// scrollDown 把内容往上推大半屏：慢拖、拖完停一下不带惯性，相邻两屏有重叠，截图不漏内容。
    @MainActor
    private func scrollDown(_ app: XCUIApplication) {
        // 从最左边的留白拖：页面中间可能正好是输入框，在输入框上拖会变成移动光标而不是滚动。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
    }

    /// reveal 一直翻，直到 `element` 完整落在屏幕里；`clearOfToasts` 要求它在屏幕上 70% 以内：三条提示叠起来占底部约四分之一。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, clearOfToasts: Bool = false) {
        let limit = app.frame.height * (clearOfToasts ? 0.7 : 0.9)
        for _ in 0..<maxPages {
            if element.exists && element.isHittable && element.frame.maxY < limit {
                settle(element)
                return
            }
            scrollDown(app)
        }
        XCTFail("翻了 \(maxPages) 屏还没找到 \(element)")
    }

    /// settle 等 `element` 的位置不再变：拖动结束后列表还会滑一小段，这时点下去只会被当成「停住滚动」而不是点按钮。
    @MainActor
    private func settle(_ element: XCUIElement) {
        var last = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.2)
            let now = element.frame
            if now == last { return }
            last = now
        }
    }
}
