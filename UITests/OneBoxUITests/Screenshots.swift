import XCTest

extension XCTestCase {
    /// attachScreenshot 把当前屏幕截成一个测试附件，名字写成 `<场景>-<light|dark>-<尺寸>`；
    /// `node scripts/ios.mjs screenshots` 把这些附件导出成 PNG，由人（和 agent）逐张看。附件要设 `.keepAlways`，不然测试通过后会被丢掉。
    @MainActor
    func attachScreenshot(_ name: String) {
        FailureEvidence.install()
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// waitUntilGone 等一个元素消失；到时间还在就记一次失败，带上说明。
    @MainActor
    func waitUntilGone(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 5) {
        let gone = NSPredicate(format: "exists == false")
        let result = XCTWaiter().wait(for: [expectation(for: gone, evaluatedWith: element)], timeout: timeout)
        XCTAssertEqual(result, .completed, message)
    }

    /// waitUntil 等一个元素满足条件（NSPredicate 格式，如 `label CONTAINS '秒'`）；到时间还不满足就记一次失败，带上说明。
    @MainActor
    func waitUntil(_ element: XCUIElement, _ format: String, _ message: String, timeout: TimeInterval = 5) {
        let predicate = NSPredicate(format: format)
        let result = XCTWaiter().wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: timeout)
        XCTAssertEqual(result, .completed, message)
    }

    /// tapWhenSettled 等元素的位置停稳、点得到，再点它：键盘升起时内容会滑动，XCUITest 不一定等动画结束，
    /// 直接点会落在它滑走之前的位置上。
    @MainActor
    func tapWhenSettled(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "要点的元素得先出现：\(element)")
        var last = element.frame
        var steadySamples = 0
        for _ in 0..<40 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = element.frame
            steadySamples = now == last ? steadySamples + 1 : 0
            last = now
            if steadySamples >= 3 && element.isHittable { break }
        }
        element.tap()
    }
}
