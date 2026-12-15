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

    /// setSlider 把按格走的滑块拖到值为 `target`。滑块的无障碍值是页面自己写的一句话（「1 张」「615.00」），系统的
    /// `adjust(toNormalizedSliderPosition:)` 读不懂它，所以按「值在 `range` 里的位置」估一下要拖多远，拖完再读一次值、
    /// 差半格以上就按新的位置再拖。手指要先挪出一小段滑块才肯跟，一格只有十几点宽时一格的拖动会被吃光：
    /// 一轮没动就比上一轮多拖一点，动了就回到刚好的距离，免得越过目标。落在目标上之后的核对由调用方做（读数或按钮上的字）。
    @MainActor
    func setSlider(
        _ slider: XCUIElement, to target: Double, in range: ClosedRange<Double>, step: Double,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "滑块要先出现：\(slider)", file: file, line: line)
        var extra = 0.0
        var previous: Double?
        for _ in 0..<8 {
            guard let current = sliderNumber(slider) else {
                XCTFail("读不出滑块的值：\(String(describing: slider.value))", file: file, line: line)
                return
            }
            if abs(current - target) < step / 2 { return }
            extra = current == previous ? extra + 12 : 0
            previous = current
            dragSlider(
                slider, from: sliderFraction(current, in: range), to: sliderFraction(target, in: range), extra: extra)
        }
        if let current = sliderNumber(slider), abs(current - target) < step / 2 { return }
        XCTFail("滑块没能拖到 \(target)，停在 \(String(describing: slider.value))", file: file, line: line)
    }

    /// sliderNumber 读滑块的值里的第一个数：「1.5 张」「615.00」「30.0 美元」。
    @MainActor
    private func sliderNumber(_ slider: XCUIElement) -> Double? {
        guard let text = slider.value as? String,
            let match = text.range(of: #"[0-9]+(\.[0-9]+)?"#, options: .regularExpression)
        else { return nil }
        return Double(text[match])
    }

    /// sliderFraction 是 `value` 在 `range` 里的位置，0 到 1；两头一样宽时没有可拖的范围，算 0。
    private func sliderFraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        guard range.upperBound > range.lowerBound else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
    }

    /// dragSlider 按住滑块的手柄，从 `from` 拖到 `to`（占整根滑块的比例，0 到 1）。手柄的中心离两头各留半个手柄宽，
    /// 起手与落点都按这个换算；半个手柄宽量不到，取 16 点，差几点不影响按得住手柄，也不影响拖过的距离占比。
    /// 目标是 0 或 1（拖到头）时多拖出去一点：落点差几点就会停在头前面的一格，系统会把越界的收回范围里。
    /// `extra` 是在目标之外再多拖的点数，朝拖动的方向。
    @MainActor
    private func dragSlider(_ slider: XCUIElement, from: Double, to: Double, extra: Double) {
        let width = Double(slider.frame.width)
        let inset = 16.0
        let track = max(width - 2 * inset, 1)
        func point(_ fraction: Double) -> XCUICoordinate {
            let x = (inset + fraction * track) / width
            return slider.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        }
        let beyond = extra / track
        let direction = to >= from ? 1.0 : -1.0
        let end = to >= 1 ? 1.05 + beyond : (to <= 0 ? -0.05 - beyond : to + direction * beyond)
        point(from).press(forDuration: 0.1, thenDragTo: point(end))
    }
}
