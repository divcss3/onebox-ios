import XCTest

/// 文件管理界面测试：夹具回放，不连真实服务器。
final class FilesTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testDefaultListLight() {
        let app = launch(.light)
        XCTAssertTrue(app.descendants(matching: .any)["files.row.102"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["files.loadMore"].exists)
        attachScreenshot("files-default-light-standard")
    }

    @MainActor
    func testDefaultListDark() {
        let app = launch(.dark)
        XCTAssertTrue(app.descendants(matching: .any)["files.row.102"].waitForExistence(timeout: 12))
        attachScreenshot("files-default-dark-standard")
    }

    @MainActor
    func testEmptyState() {
        let app = launch(.light, scenario: "empty")
        XCTAssertTrue(app.staticTexts["还没有文件，上传第一个吧。"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.descendants(matching: .any)["emptyState"].exists, "整页没有内容时用带图标的空状态，不是一行字")
        XCTAssertTrue(
            app.staticTexts["单个文件最大 100 MB。文件通过公开链接访问，知道链接的人都能打开。"].exists, "没有文件时公开链接的提醒也在")
        attachScreenshot("files-empty-light-standard")
    }

    // MARK: 加载中

    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, scenario: "loading")
        let loading = app.descendants(matching: .any)["loadState.loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(loading.frame.height, 60, "加载中是几行骨架，不是一行「正在加载…」")
        XCTAssertFalse(app.descendants(matching: .any)["files.row.102"].exists, "还没读到，不该有文件行")
        XCTAssertTrue(
            app.staticTexts["单个文件最大 100 MB。文件通过公开链接访问，知道链接的人都能打开。"].exists, "加载时公开链接的提醒也在")
        attachScreenshot("files-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, scenario: "loading")
        XCTAssertTrue(app.descendants(matching: .any)["loadState.loading"].waitForExistence(timeout: 12))
        attachScreenshot("files-loading-dark-standard")
    }

    @MainActor
    func testEmptyDark() {
        let app = launch(.dark, scenario: "empty")
        XCTAssertTrue(app.staticTexts["还没有文件，上传第一个吧。"].waitForExistence(timeout: 12))
        attachScreenshot("files-empty-dark-standard")
    }

    @MainActor
    func testLoadFailure() {
        let app = launch(.light, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载文件"].waitForExistence(timeout: 12))
        attachScreenshot("files-error-light-standard")
    }

    @MainActor
    func testLoadFailureDark() {
        let app = launch(.dark, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载文件"].waitForExistence(timeout: 12))
        attachScreenshot("files-error-dark-standard")
    }

    // MARK: 操作流程

    @MainActor
    func testLongNameIsTruncatedWithoutBreakingTheRow() {
        let app = launch(.light)
        let row = app.descendants(matching: .any)["files.row.103"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        XCTAssertTrue(row.label.contains("2026年春节全家福合影"), "朗读的标签里要有完整的文件名：\(row.label)")
        attachScreenshot("files-long-name-light-standard")
    }

    @MainActor
    func testLoadMoreAppendsTheNextPage() {
        let app = launch(.light)
        let loadMore = app.buttons["files.loadMore"]
        XCTAssertTrue(loadMore.waitForExistence(timeout: 12))
        XCTAssertFalse(app.descendants(matching: .any)["files.row.100"].exists, "翻页前不该有下一页的内容")

        loadMore.tap()

        XCTAssertTrue(app.descendants(matching: .any)["files.row.100"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["files.row.102"].exists, "翻页不能把已有的行弄丢")
        XCTAssertTrue(waitForDisappearance(of: loadMore), "没有更多时「加载更多」应当消失")
        attachScreenshot("files-after-load-more-light-standard")
    }

    @MainActor
    func testSwipeDeleteAsksForConfirmationThenRemovesTheRow() {
        let app = launch(.light)
        let row = app.descendants(matching: .any)["files.row.102"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))

        row.swipeLeft()
        let delete = app.buttons["files.delete.102"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "左划应当露出「删除」")
        attachScreenshot("files-swipe-delete-light-standard")
        delete.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "删除前要有确认")
        XCTAssertTrue(row.exists, "还没确认，行不能先消失")
        XCTAssertTrue(alert.staticTexts["删除文件？"].exists)
        XCTAssertTrue(
            alert.staticTexts["「假期照片.png」删除后无法恢复，它的公开链接也会立刻失效。"].exists, "确认框要写明删的是哪个文件、后果是什么")
        attachScreenshot("files-delete-confirm-light-standard")
        alert.buttons["删除"].tap()

        XCTAssertTrue(waitForToast("success", containing: "已删除", in: app), "删除成功要有提示")
        XCTAssertTrue(waitForDisappearance(of: row), "删除成功后这一行应当消失")
        XCTAssertTrue(app.descendants(matching: .any)["files.row.101"].exists, "别的行不受影响")
    }

    @MainActor
    func testCancellingTheDeleteConfirmationKeepsTheRow() {
        let app = launch(.light)
        let row = app.descendants(matching: .any)["files.row.102"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))

        row.swipeLeft()
        app.buttons["files.delete.102"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["取消"].tap()

        XCTAssertFalse(
            app.descendants(matching: .any)["toast.success"].waitForExistence(timeout: 2), "取消了就不该删、不该有成功提示")
        XCTAssertTrue(row.exists)
    }

    @MainActor
    func testSwipeRightCopiesTheLink() {
        let app = launch(.light)
        let row = app.descendants(matching: .any)["files.row.102"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))

        row.swipeRight()
        let copy = app.buttons["files.copy.102"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "右划应当露出「复制链接」")
        attachScreenshot("files-swipe-copy-light-standard")
        copy.tap()

        XCTAssertTrue(waitForToast("success", containing: "已复制链接", in: app))
        attachScreenshot("files-copy-toast-light-standard")
    }

    @MainActor
    func testUploadMenuOffersFilesAndPhotos() {
        let app = launch(.light)
        let upload = app.buttons["files.upload"]
        XCTAssertTrue(upload.waitForExistence(timeout: 12))

        upload.tap()

        XCTAssertTrue(app.buttons["文件"].waitForExistence(timeout: 5), "菜单里要有「文件」")
        XCTAssertTrue(app.buttons["照片与视频"].exists, "菜单里要有「照片与视频」")
        attachScreenshot("files-upload-menu-light-standard")
    }

    @MainActor
    func testUploadEntryLivesInTheNavigationBar() {
        let app = launch(.light)
        let upload = app.buttons["files.upload"]
        XCTAssertTrue(upload.waitForExistence(timeout: 12))
        XCTAssertTrue(upload.isHittable)
        XCTAssertLessThan(upload.frame.midY, 140, "上传入口在导航栏里，不是右下角的悬浮按钮：\(upload.frame)")
        XCTAssertGreaterThan(upload.frame.midX, app.frame.width * 0.7, "导航栏右侧：\(upload.frame)")
    }

    @MainActor
    func testUploadHintIsAlwaysVisible() {
        let app = launch(.light)
        XCTAssertTrue(app.descendants(matching: .any)["files.row.102"].waitForExistence(timeout: 12))
        let hint = app.staticTexts["单个文件最大 100 MB。文件通过公开链接访问，知道链接的人都能打开。"]
        XCTAssertTrue(hint.exists, "公开链接的风险要常驻在列表顶部")
    }

    // MARK: 在线编辑

    @MainActor
    func testEditingTextSavesOverTheSameFile() {
        let app = launch(.light, scenario: "text")
        let row = app.descendants(matching: .any)["files.row.301"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))

        row.swipeLeft()
        let edit = app.buttons["files.edit.301"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "左划文本文件应当露出「编辑」")
        attachScreenshot("files-swipe-edit-light-standard")
        tapWhenSettled(edit)

        XCTAssertTrue(app.descendants(matching: .any)["files.editor"].waitForExistence(timeout: 10))
        let text = app.textViews["files.editor.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        XCTAssertEqual(text.value as? String, "hello")
        attachScreenshot("files-editor-light-standard")

        tapWhenSettled(text)
        text.typeText(" world")
        tapWhenSettled(app.buttons["files.editor.save"])

        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any)["files.editor"]))
        let updated = app.descendants(matching: .any)["files.row.301"]
        XCTAssertTrue(updated.waitForExistence(timeout: 10))
        XCTAssertTrue(updated.label.contains("11 B"), "保存后原行更新为新大小，公开名不变：\(updated.label)")
    }

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("files", appearance, scenario: scenario)
    }
}
