import XCTest

/// FailureEvidence 在界面测试记下失败的那一刻截一张屏，当作附件留下来：
/// 一句「XCTAssertTrue failed」说不出测试停在了哪个界面，截图可以。
/// `node scripts/ios.mjs screenshots` 把它与别的截图一起导出，文件名是 `failure-<类>-<方法>`。
/// 测试包没有自己的入口，所以由 `launchTool` 与 `attachScreenshot` 在第一次用到时登记，各个测试类不必改。
final class FailureEvidence: NSObject, XCTestObservation {
    // 登记的观察者要自己拿住：观察中心不保证持有它。
    @MainActor private static var observer: FailureEvidence?
    /// 截图时又记下的失败（比如截不了屏）不再截第二次，免得无限递归。
    @MainActor private static var capturing = false

    @MainActor
    static func install() {
        guard observer == nil else { return }
        let created = FailureEvidence()
        observer = created
        XCTestObservationCenter.shared.addTestObserver(created)
    }

    func testCase(_ testCase: XCTestCase, didRecord issue: XCTIssue) {
        // 断言失败都记在跑测试的主线程上；别的线程（超时、系统打断）不去碰界面。
        guard Thread.isMainThread else { return }
        // 只把名字（字符串）带进主线程的闭包：测试用例对象不能跨过去，附件挂在当前测试的活动上，用不着它。
        let name = "failure-" + Self.stem(of: testCase.name)
        MainActor.assumeIsolated {
            guard !Self.capturing else { return }
            Self.capturing = true
            defer { Self.capturing = false }
            XCTContext.runActivity(named: name) { activity in
                let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                attachment.name = name
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
        }
    }

    /// stem 把 `-[OneBoxUITests.SystemTests testFoo]` 变成 `SystemTests-testFoo`：附件名会成为导出的文件名。
    private static func stem(of name: String) -> String {
        let words = name.split { !($0.isLetter || $0.isNumber || $0 == "_") }.map(String.init)
        return (words.count == 3 ? Array(words.dropFirst()) : words).joined(separator: "-")
    }
}
