import XCTest

/// FixtureAppearance 与 FixtureTextSize 是各工具界面测试共用的两个维度：浅色 / 深色、标准字号 / 无障碍 XL。
enum FixtureAppearance: String { case light, dark }

enum FixtureTextSize: String {
    case standard, xl

    var category: String? { self == .xl ? "UICTContentSizeCategoryAccessibilityXL" : nil }
}

extension XCTestCase {
    /// launchTool 以夹具模式、已登录状态直接打开某个工具；`scenario` 选夹具里的某一组回答（见 `Fixtures/routes.json`）。
    /// `arguments` 是追加的启动参数：`-键 值` 会盖掉本机 `UserDefaults` 里同名的偏好，让依赖偏好的测试不被前一次运行留下的状态影响。
    @MainActor
    func launchTool(
        _ id: String, _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil,
        arguments: [String] = []
    ) -> XCUIApplication {
        FailureEvidence.install()
        let app = XCUIApplication()
        app.launchArguments += [
            "-OneBoxFixtureMode", "YES", "-OneBoxSignedIn", "YES", "-OneBoxOpenTool", id,
            "-OneBoxColorScheme", appearance.rawValue,
        ]
        if let category = size.category { app.launchArguments += ["-UIPreferredContentSizeCategoryName", category] }
        if let scenario { app.launchArguments += ["-OneBoxFixtureScenario", scenario] }
        app.launchArguments += arguments
        app.launch()
        return app
    }

    /// revealPair 把币安页横滑条里指定的交易对卡片滑进屏幕并返回它；卡片在屏幕外时先在一张看得见的卡片上向左滑。
    @MainActor
    func revealPair(_ symbol: String, in app: XCUIApplication) -> XCUIElement {
        let target = app.descendants(matching: .any)["binance.pair.\(symbol)"]
        XCTAssertTrue(target.waitForExistence(timeout: 12), "交易对卡片得先出现：\(symbol)")
        let cards = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier MATCHES %@", "binance\\.pair\\.[A-Z]+USDT"))
        for _ in 0..<8 {
            if target.isHittable { break }
            if let visible = cards.allElementsBoundByIndex.first(where: { $0.isHittable }) {
                visible.swipeLeft()
            } else {
                app.swipeLeft()
            }
        }
        return target
    }

    /// waitForToast 等一条提示出现：提示的无障碍标识是 `toast.<类型>`，文字读作「成功：已删除」这样的整句。
    @MainActor
    func waitForToast(
        _ kind: String, containing message: String, in app: XCUIApplication, timeout: TimeInterval = 10
    ) -> Bool {
        let toast = app.descendants(matching: .any)["toast.\(kind)"]
        guard toast.waitForExistence(timeout: timeout) else { return false }
        return toast.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", message)).firstMatch.exists
    }

    /// waitForDisappearance 等一个元素消失，到时间还在就返回 false。
    @MainActor
    func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    /// dragPage 默认用屏幕最右边的空白处（`x` 是水平方向的相对位置）把页面往上（`up`）或往下拖一屏的一半：页面中间可能是地图，
    /// 落在地图上的拖动归地图、不会滚动页面，所以不能用 `swipeUp()` 这种从正中起手的滑动。
    /// 页面很高时滚动条的把手也停在最右边那一列，起手落在它上面，拖的就是滚动条、页面被拖回开头；
    /// 页面里没有地图时可以改用 `x: 0.5` 避开它。
    @MainActor
    func dragPage(in app: XCUIApplication, up: Bool, x: CGFloat = 0.97) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.75 : 0.25))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: up ? 0.25 : 0.75))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    /// scrollUntilHittable 往下滚到元素进入视野并点得到（最多 `swipes` 次）：惰性栈里没滚到的元素可能还没造出来，所以先要求它存在。
    @MainActor
    func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 16, x: CGFloat = 0.97)
        -> Bool
    {
        var tries = 0
        while !(element.exists && element.isHittable), tries < swipes {
            dragPage(in: app, up: true, x: x)
            tries += 1
        }
        return element.exists && element.isHittable
    }

    /// pickWeizhangSample 从违章举报页导航栏里的「选择视频」菜单里选夹具模式多出来的示例视频。
    @MainActor
    func pickWeizhangSample(in app: XCUIApplication) {
        tapWhenSettled(app.buttons["weizhang.pick"])
        tapWhenSettled(app.buttons["示例视频"])
    }

    /// weizhangTab 是违章举报页分段控件里的一段。`raw` 是标签的取值（`local`、`0`、`3`、`4`，
    /// 依次是待提交、受理中、通过、未通过），段按这个顺序排；段没有自己的标识符，只能按序号取，读作「待提交 4」这样带着数量。
    @MainActor
    func weizhangTab(_ raw: String, in app: XCUIApplication) -> XCUIElement {
        let order = ["local", "0", "3", "4"]
        return app.segmentedControls["weizhang.tabs"].buttons.element(boundBy: order.firstIndex(of: raw) ?? 0)
    }

    /// tapWeizhangMenuItem 点开违章举报页导航栏右侧的「更多操作」菜单，再点其中的一项（打点记录、举报人资料）。
    @MainActor
    func tapWeizhangMenuItem(_ identifier: String, in app: XCUIApplication) {
        tapWhenSettled(app.buttons["weizhang.menu"])
        tapWhenSettled(app.buttons[identifier])
    }
}
