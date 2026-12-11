import XCTest

/// 违章举报「待提交」卡片上的操作：立即举报（失败的叫重新举报）与删除，各点两下才生效。夹具回放，不连真实的上游，更不会提交真实的举报。
/// 夹具是静态回放：提交或删除之后再读列表，给的还是原来那份；所以这里看的是点击当下页面自己的反应
/// （按钮的读法、提示、被删的卡片消失），请求体与列表的后续变化由单元测试守着。
/// 默认的列表里有一条「正在提交」的举报（盯得紧，3 秒读一次），会把被删掉的卡片读回来，所以删除的测试用没有提交中举报的 `reports-ambiguous`。
final class WeizhangReportActionsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 卡片上有什么按钮

    @MainActor
    func testEveryCardOffersTheRightButtons() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.report.3.plate", in: app).waitForExistence(timeout: 12))

        XCTAssertEqual(app.buttons["weizhang.report.3.view"].label, "查看详情 粤B11111")
        XCTAssertEqual(app.buttons["weizhang.report.3.submit"].label, "立即举报 粤B11111")
        XCTAssertEqual(app.buttons["weizhang.report.3.delete"].label, "删除 粤B11111")
        XCTAssertFalse(app.buttons["weizhang.report.3.cancel"].exists, "没问过就没有「取消」")

        XCTAssertEqual(app.buttons["weizhang.report.2.submit"].label, "立即举报 粤B22222", "等着重试的也能马上举报")

        XCTAssertTrue(app.buttons["weizhang.report.4.view"].exists, "提交中的也能看详情")
        XCTAssertFalse(app.buttons["weizhang.report.4.submit"].exists, "正在提交的不能再提交")
        XCTAssertFalse(app.buttons["weizhang.report.4.delete"].isEnabled, "正在提交的删不掉：按钮灰着")
        attachScreenshot("weizhang-report-actions-light-standard")

        XCTAssertTrue(scrollUntilHittable(app.buttons["weizhang.report.1.submit"], in: app))
        XCTAssertEqual(app.buttons["weizhang.report.1.submit"].label, "重新举报 粤B99999", "失败了的叫重新举报")
        XCTAssertTrue(app.buttons["weizhang.report.1.delete"].isEnabled)
    }

    // MARK: 立即举报

    @MainActor
    func testSubmitAsksOnceBeforeItGoes() {
        let app = launch(.light, .standard)
        let submit = app.buttons["weizhang.report.3.submit"]
        tapWhenSettled(submit)

        XCTAssertEqual(submit.label, "确认举报 粤B11111", "第一下只是问一声：同一个按钮变成「确认举报」")
        let cancel = app.buttons["weizhang.report.3.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertEqual(cancel.label, "取消举报 粤B11111")
        XCTAssertEqual(app.buttons["weizhang.report.3.delete"].label, "删除 粤B11111", "没动删除")
        XCTAssertFalse(item("toast.success", in: app).exists, "还没有提交")
        attachScreenshot("weizhang-report-submit-confirm-light-standard")

        tapWhenSettled(cancel)
        waitUntil(submit, "label == '立即举报 粤B11111'", "取消之后回到原样")
        XCTAssertFalse(cancel.exists)

        tapWhenSettled(submit)
        tapWhenSettled(submit)
        XCTAssertTrue(waitForToast("success", containing: "已开始提交", in: app), "第二下才去请求：服务器答了才提示")
        waitUntil(submit, "label == '立即举报 粤B11111'", "提交请求结束之后，确认状态收起")
        attachScreenshot("weizhang-report-submit-started-light-standard")
    }

    @MainActor
    func testConfirmingKeepsEveryActionOnOneLine() {
        let app = launch(.light, .standard)
        tapWhenSettled(app.buttons["weizhang.report.3.submit"])
        XCTAssertTrue(app.buttons["weizhang.report.3.cancel"].waitForExistence(timeout: 5))
        let buttons = ["view", "cancel", "submit", "delete"].map { app.buttons["weizhang.report.3.\($0)"] }
        let line = buttons[0].frame.midY
        for button in buttons {
            XCTAssertEqual(button.frame.midY, line, accuracy: 2, "「\(button.label)」与详情在同一行：问一声时卡片不长高")
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, "热区不小于 44 pt")
        }
        let lefts = buttons.map(\.frame.minX)
        XCTAssertEqual(lefts, lefts.sorted(), "四格从左到右依次是详情、取消、确认举报、删除")
    }

    @MainActor
    func testRetryingAFailedReportUsesTheSameTwoSteps() {
        let app = launch(.light, .standard)
        let again = app.buttons["weizhang.report.1.submit"]
        XCTAssertTrue(scrollUntilHittable(again, in: app))
        tapWhenSettled(again)
        XCTAssertEqual(again.label, "确认举报 粤B99999")
        tapWhenSettled(again)
        XCTAssertTrue(waitForToast("success", containing: "已开始提交", in: app))
    }

    @MainActor
    func testSubmitRefusedShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "submit-failed")
        let submit = app.buttons["weizhang.report.3.submit"]
        tapWhenSettled(submit)
        tapWhenSettled(submit)
        XCTAssertTrue(
            waitForToast("error", containing: "举报人资料还没填全：身份证号、token。请先在「举报人资料」里补上", in: app),
            "服务器自己的解释原样显示")
        waitUntil(submit, "label == '立即举报 粤B11111'", "失败之后确认状态收起，要再来就从头问起")
        attachScreenshot("weizhang-report-submit-failed-light-standard")
    }

    // MARK: 删除

    @MainActor
    func testDeleteAsksOnceBeforeItGoes() {
        let app = launch(.light, .standard, scenario: "reports-ambiguous")
        let delete = app.buttons["weizhang.report.1.delete"]
        tapWhenSettled(delete)

        XCTAssertEqual(delete.label, "确认删除 粤B99999", "第一下只是问一声")
        let cancel = app.buttons["weizhang.report.1.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertEqual(cancel.label, "取消删除 粤B99999")
        XCTAssertTrue(item("weizhang.report.1.plate", in: app).exists, "还没有删")
        attachScreenshot("weizhang-report-delete-confirm-light-standard")

        tapWhenSettled(cancel)
        waitUntil(delete, "label == '删除 粤B99999'", "取消之后回到原样")

        tapWhenSettled(delete)
        tapWhenSettled(delete)
        XCTAssertTrue(waitForToast("success", containing: "已删除", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.report.1.plate", in: app)), "删了的卡片从列表里消失")
        XCTAssertTrue(item("weizhang.reports.empty", in: app).waitForExistence(timeout: 5), "没有别的举报了，列表空着")
        attachScreenshot("weizhang-report-deleted-light-standard")
    }

    @MainActor
    func testDeleteRefusedShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "delete-failed")
        let delete = app.buttons["weizhang.report.2.delete"]
        tapWhenSettled(delete)
        tapWhenSettled(delete)
        XCTAssertTrue(
            waitForToast("error", containing: "这条举报正在提交，等提交完成后再删除", in: app), "刚好被后台领走去提交了：服务器拒绝，原样告诉")
        XCTAssertTrue(item("weizhang.report.2.plate", in: app).exists, "没删成，卡片还在")
        waitUntil(delete, "label == '删除 粤B22222'", "失败之后确认状态收起")
    }

    // MARK: 同一时刻只问一件事

    @MainActor
    func testOneQuestionPerCardAndCardsAreIndependent() {
        let app = launch(.light, .standard)
        let submit3 = app.buttons["weizhang.report.3.submit"]
        let delete3 = app.buttons["weizhang.report.3.delete"]
        let submit2 = app.buttons["weizhang.report.2.submit"]

        tapWhenSettled(submit3)
        XCTAssertEqual(submit3.label, "确认举报 粤B11111")
        tapWhenSettled(delete3)
        XCTAssertEqual(delete3.label, "确认删除 粤B11111", "又问删除了")
        waitUntil(submit3, "label == '立即举报 粤B11111'", "同一张卡片一次只问一件事，前一个问题作废")
        XCTAssertEqual(app.buttons["weizhang.report.3.cancel"].label, "取消删除 粤B11111")

        // 另一张卡片自己问自己的，不受这张影响。
        XCTAssertTrue(scrollUntilHittable(submit2, in: app))
        tapWhenSettled(submit2)
        XCTAssertEqual(submit2.label, "确认举报 粤B22222")
        var tries = 0
        while !(delete3.exists && delete3.isHittable), tries < 8 {
            dragPage(in: app, up: false)
            tries += 1
        }
        XCTAssertEqual(delete3.label, "确认删除 粤B11111", "这张卡片的问题还在")
    }

    // MARK: 深色与大字

    @MainActor
    func testConfirmingDark() {
        let app = launch(.dark, .standard)
        let submit = app.buttons["weizhang.report.3.submit"]
        tapWhenSettled(submit)
        XCTAssertEqual(submit.label, "确认举报 粤B11111")
        attachScreenshot("weizhang-report-submit-confirm-dark-standard")
        tapWhenSettled(app.buttons["weizhang.report.3.cancel"])
        let delete = app.buttons["weizhang.report.3.delete"]
        tapWhenSettled(delete)
        XCTAssertEqual(delete.label, "确认删除 粤B11111")
        attachScreenshot("weizhang-report-delete-confirm-dark-standard")
    }

    @MainActor
    func testConfirmingAccessibilityXL() {
        let app = launch(.light, .xl)
        let submit = app.buttons["weizhang.report.3.submit"]
        // 列表里没有地图，从正中起手：大字下列表很长，起手落在滚动条的把手上拖的就是滚动条、页面被拖回开头。
        XCTAssertTrue(scrollUntilHittable(submit, in: app, x: 0.5))
        attachScreenshot("weizhang-report-actions-light-xl")
        tapWhenSettled(submit)
        XCTAssertEqual(submit.label, "确认举报 粤B11111")
        // 大字下三个按钮加「取消」放不进一行：竖着排，四个按钮都在卡片里；排版的好坏看截图。
        XCTAssertTrue(app.buttons["weizhang.report.3.cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["weizhang.report.3.view"].exists)
        XCTAssertTrue(app.buttons["weizhang.report.3.delete"].exists)
        let view = app.buttons["weizhang.report.3.view"].frame
        let cancel = app.buttons["weizhang.report.3.cancel"].frame
        XCTAssertEqual(view.minX, cancel.minX, accuracy: 1, "上下排时每一格一样宽、对齐，图标没有溢出到卡片的内边距里")
        XCTAssertLessThan(view.maxY, cancel.minY + 1, "上下排：详情在取消上面")
        attachScreenshot("weizhang-report-submit-confirm-light-xl")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("weizhang", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }
}
