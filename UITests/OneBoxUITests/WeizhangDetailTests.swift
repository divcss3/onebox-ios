import XCTest

/// 违章举报详情弹层的界面测试：夹具回放，不连真实的上游，不提交任何举报。
/// 视频与截图是夹具里的小文件（`Fixtures/weizhang/sample-drive.mp4`、`sample-shot.png`），走的是和真实服务器同一条「带登录凭据下载」的路。
final class WeizhangDetailTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 从待提交打开

    @MainActor
    func testDetailOfAPendingReportLight() {
        let app = launch(.light)
        openDetail(ofReport: 3, in: app)

        XCTAssertTrue(app.navigationBars["粤B11111 · 变道不打灯"].exists, "标题是车牌与举报类型")
        XCTAssertEqual(item("weizhang.detail.status", in: app).label, "待提交")
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "进来只摆播放按钮")
        XCTAssertFalse(item("weizhang.detail.video.player", in: app).exists, "还没点播放，不下载也不出播放器")
        XCTAssertFalse(item("weizhang.detail.video.loading", in: app).exists, "还没点播放，不算在下载")
        attachScreenshot("weizhang-detail-video-idle-light-standard")
        tapWhenSettled(play)
        XCTAssertTrue(item("weizhang.detail.video.player", in: app).waitForExistence(timeout: 15), "点播放之后下载好了就能播")
        XCTAssertFalse(item("weizhang.detail.video.loading", in: app).exists)
        for (seq, time) in [(1, "0:04.2"), (2, "0:05.2"), (3, "0:06.2")] {
            XCTAssertEqual(app.buttons["weizhang.detail.shot.\(seq)"].label, "放大第 \(seq) 张截图")
            XCTAssertEqual(item("weizhang.detail.shot.\(seq).time", in: app).label, time, "截图下面写取自视频的哪一刻")
        }
        attachScreenshot("weizhang-detail-light-standard")

        XCTAssertEqual(item("weizhang.detail.row.time", in: app).label, "2026-12-07 08:15:30")
        XCTAssertEqual(item("weizhang.detail.row.type", in: app).label, "变道不打灯")
        XCTAssertEqual(item("weizhang.detail.row.plate", in: app).label, "粤B11111（蓝牌）")
        XCTAssertEqual(item("weizhang.detail.row.addr", in: app).label, "示例大道与示例路交叉口")
        XCTAssertEqual(item("weizhang.detail.row.locate", in: app).label, "示例大道与示例路交叉口附近")
        XCTAssertEqual(item("weizhang.detail.row.coords", in: app).label, "22.543100, 114.057900")
        XCTAssertEqual(
            item("weizhang.detail.row.description", in: app).label, "81001起步、转弯、变更车道、靠边停车不按规定使用转向灯")
        XCTAssertEqual(item("weizhang.detail.row.clip", in: app).label, "0:03.5 至 0:12.0（8.5 秒）")
        XCTAssertTrue(item("weizhang.detail.row.source", in: app).label.hasPrefix("fixture-clip-3.mp4（"))
        XCTAssertTrue(item("weizhang.detail.row.planned", in: app).exists, "待提交的写计划提交的时刻")
        XCTAssertFalse(item("weizhang.detail.row.error", in: app).exists, "没有失败就没有这一行")
        XCTAssertFalse(item("weizhang.detail.row.report-num", in: app).exists, "没经过上游的没有编号")
        XCTAssertEqual(item("weizhang.detail.row.time.label", in: app).label, "违法时间")

        XCTAssertTrue(scrollUntilHittable(item("weizhang.detail.row.planned", in: app), in: app))
        attachScreenshot("weizhang-detail-light-scrolled")
    }

    @MainActor
    func testDetailDark() {
        let app = launch(.dark)
        openDetail(ofReport: 3, in: app)
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertFalse(item("weizhang.detail.video.player", in: app).exists, "没点播放不下载")
        tapWhenSettled(play)
        XCTAssertTrue(item("weizhang.detail.video.player", in: app).waitForExistence(timeout: 15))
        attachScreenshot("weizhang-detail-dark-standard")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.detail.row.planned", in: app), in: app))
        attachScreenshot("weizhang-detail-dark-scrolled")
    }

    @MainActor
    func testDetailClosesWithTheCloseButton() {
        let app = launch(.light)
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.close"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.detail", in: app)))
        XCTAssertTrue(item("weizhang.report.3.plate", in: app).exists, "回到待提交的列表")
    }

    // MARK: 失败的举报

    @MainActor
    func testDetailOfAFailedReportShowsTheReason() {
        let app = launch(.light, scenario: "reports-ambiguous")
        openDetail(ofReport: 1, in: app)
        XCTAssertEqual(item("weizhang.detail.status", in: app).label, "提交失败")
        XCTAssertTrue(scrollUntilHittable(item("weizhang.detail.row.error", in: app), in: app))
        let reason = item("weizhang.detail.row.error", in: app)
        XCTAssertEqual(
            reason.label, "服务重启时这条举报正在提交，不知道上游有没有收到。请先到官方小程序确认，再决定要不要重新提交")
        XCTAssertEqual(item("weizhang.detail.row.error.label", in: app).label, "失败原因")
        XCTAssertFalse(item("weizhang.detail.row.planned", in: app).exists, "失败了的没有计划提交的时刻")
        attachScreenshot("weizhang-detail-failed-light-standard")
    }

    // MARK: 视频

    @MainActor
    func testVideoShowsProgressWhileDownloading() {
        let app = launch(.light, scenario: "video-slow")
        openDetail(ofReport: 3, in: app)
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertFalse(item("weizhang.detail.video.loading", in: app).exists, "没点播放不下载")
        tapWhenSettled(play)
        let loading = item("weizhang.detail.video.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 10))
        XCTAssertEqual(loading.label, "正在下载视频…")
        XCTAssertFalse(item("weizhang.detail.video.player", in: app).exists)
        attachScreenshot("weizhang-detail-video-loading-light-standard")

        // 下载到一半就关掉：不留着等，也不崩。
        tapWhenSettled(app.buttons["weizhang.detail.close"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.detail", in: app)))
    }

    @MainActor
    func testVideoFailureOffersRetry() {
        let app = launch(.light, scenario: "video-failed")
        openDetail(ofReport: 3, in: app)
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["无法加载视频"].exists, "没点播放不会失败")
        tapWhenSettled(play)
        XCTAssertTrue(app.staticTexts["无法加载视频"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["不存在"].exists, "原因写在视频框里，不弹提示")
        XCTAssertFalse(item("weizhang.detail.video.player", in: app).exists)
        let retry = app.buttons["weizhang.detail.video.retry"]
        XCTAssertTrue(retry.exists)
        XCTAssertTrue(app.buttons["weizhang.detail.shot.1"].exists, "视频出不来不影响看截图与各项信息")
        attachScreenshot("weizhang-detail-video-failed-light-standard")

        tapWhenSettled(retry)
        XCTAssertTrue(app.staticTexts["无法加载视频"].waitForExistence(timeout: 10), "夹具还是失败：重试之后仍是失败态")
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
    }

    @MainActor
    func testVideoFailureDark() {
        let app = launch(.dark, scenario: "video-failed")
        openDetail(ofReport: 3, in: app)
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        tapWhenSettled(play)
        XCTAssertTrue(app.staticTexts["无法加载视频"].waitForExistence(timeout: 10))
        attachScreenshot("weizhang-detail-video-failed-dark-standard")
    }

    // MARK: 截图放大

    @MainActor
    func testShotOpensInAZoomableViewer() {
        let app = launch(.light)
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.shot.2"])

        let viewer = item("weizhang.detail.shotViewer", in: app)
        XCTAssertTrue(viewer.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["第 2 张截图"].exists)
        let image = item("weizhang.detail.shotViewer.image", in: app)
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        waitUntil(image, "hittable == true", "点开的第 2 张要在眼前")
        XCTAssertEqual(image.label, "第 2 张截图")
        XCTAssertEqual(image.value as? String, "100%")
        attachScreenshot("weizhang-detail-shot-light-standard")

        image.doubleTap()
        waitUntil(image, "value == '250%'", "双击放大到固定倍数")
        attachScreenshot("weizhang-detail-shot-zoomed-light-standard")
        image.doubleTap()
        waitUntil(image, "value == '100%'", "再双击复原")

        tapWhenSettled(app.buttons["weizhang.detail.shotViewer.close"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.detail.shotViewer", in: app)))
        XCTAssertTrue(item("weizhang.detail", in: app).exists, "关掉放大图，回到详情")
    }

    @MainActor
    func testShotViewerSwipesBetweenShotsAndKeepsZoom() {
        let app = launch(.light)
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.shot.2"])
        let image = item("weizhang.detail.shotViewer.image", in: app)
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        waitUntil(image, "hittable == true", "点开的第 2 张要在眼前")
        XCTAssertTrue(app.navigationBars["第 2 张截图"].exists)

        image.swipeLeft()
        waitUntil(image, "label == '第 3 张截图'", "往左滑是下一张")
        XCTAssertTrue(app.navigationBars["第 3 张截图"].waitForExistence(timeout: 5))
        attachScreenshot("weizhang-detail-shot-next-light-standard")

        image.swipeRight()
        waitUntil(image, "label == '第 2 张截图'", "往右滑回到上一张")
        image.swipeRight()
        waitUntil(image, "label == '第 1 张截图'", "再往右是第 1 张")
        XCTAssertTrue(app.navigationBars["第 1 张截图"].waitForExistence(timeout: 5))
        image.swipeRight()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(item("weizhang.detail.shotViewer.image", in: app).label, "第 1 张截图", "第一张往右是到头")

        // 放大之后横向拖是平移，不会把图翻走；复原后又能滑。
        image.doubleTap()
        waitUntil(image, "value == '250%'", "双击放大")
        image.swipeLeft()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(item("weizhang.detail.shotViewer.image", in: app).label, "第 1 张截图", "放大时横向拖只平移不翻页")
        XCTAssertEqual(item("weizhang.detail.shotViewer.image", in: app).value as? String, "250%")
        image.doubleTap()
        waitUntil(image, "value == '100%'", "再双击复原")
        image.swipeLeft()
        waitUntil(image, "label == '第 2 张截图'", "复原之后可以翻页")
    }

    @MainActor
    func testShotPinchZooms() {
        let app = launch(.light)
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.shot.1"])
        let image = item("weizhang.detail.shotViewer.image", in: app)
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        image.pinch(withScale: 2.5, velocity: 2)
        waitUntil(image, "value != '100%'", "捏合之后倍数变了")
        XCTAssertNotEqual(image.value as? String, "100%")
    }

    @MainActor
    func testShotViewerDark() {
        let app = launch(.dark)
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.shot.3"])
        XCTAssertTrue(item("weizhang.detail.shotViewer.image", in: app).waitForExistence(timeout: 10))
        attachScreenshot("weizhang-detail-shot-dark-standard")
    }

    // MARK: 从举报记录打开

    @MainActor
    func testDetailOfARecordWithALocalCopy() {
        let app = launch(.light)
        tapWhenSettled(weizhangTab("3", in: app))
        XCTAssertTrue(item("weizhang.record.20261200021", in: app).waitForExistence(timeout: 12))
        XCTAssertFalse(
            app.buttons["weizhang.record.20261200022.view"].exists, "本地没有副本的记录没有视频与截图可看，也就没有详情")
        attachScreenshot("weizhang-record-with-detail-light-standard")

        let view = app.buttons["weizhang.record.20261200021.view"]
        XCTAssertEqual(view.label, "查看详情 粤B11111")
        tapWhenSettled(view)
        XCTAssertTrue(item("weizhang.detail", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("weizhang.detail.status", in: app).label, "审核通过", "状态以上游的审核结果为准")
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        tapWhenSettled(play)
        XCTAssertTrue(item("weizhang.detail.video.player", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["weizhang.detail.shot.1"].exists, "提交之后视频与截图还留着")
        attachScreenshot("weizhang-detail-record-light-standard")

        XCTAssertTrue(scrollUntilHittable(item("weizhang.detail.row.report-num", in: app), in: app))
        XCTAssertEqual(item("weizhang.detail.row.report-num", in: app).label, "FX20261200021")
        XCTAssertEqual(item("weizhang.detail.row.query-code", in: app).label, "Q000021")
        XCTAssertEqual(item("weizhang.detail.row.reported", in: app).label, "2026-12-06 09:31:12")
        XCTAssertFalse(item("weizhang.detail.row.reason", in: app).exists, "通过了就没有未通过的原因")
        XCTAssertTrue(item("weizhang.detail.row.submitted", in: app).exists, "提交了的写提交时间")
        XCTAssertTrue(item("weizhang.detail.row.expires", in: app).exists, "与视频保留到哪天")
        attachScreenshot("weizhang-detail-record-light-scrolled")
    }

    @MainActor
    func testRecordDetailDark() {
        let app = launch(.dark)
        tapWhenSettled(weizhangTab("3", in: app))
        tapWhenSettled(app.buttons["weizhang.record.20261200021.view"])
        XCTAssertTrue(item("weizhang.detail", in: app).waitForExistence(timeout: 10))
        let play = app.buttons["weizhang.detail.video.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        tapWhenSettled(play)
        XCTAssertTrue(item("weizhang.detail.video.player", in: app).waitForExistence(timeout: 15))
        attachScreenshot("weizhang-detail-record-dark-standard")
    }

    // MARK: 编辑

    @MainActor
    func testEditFromPendingDetailLight() {
        let app = launch(.light, scenario: "report-edit-success")
        openDetail(ofReport: 3, in: app)
        XCTAssertTrue(app.buttons["weizhang.detail.edit"].exists, "待提交的详情里有「编辑」")
        tapWhenSettled(app.buttons["weizhang.detail.edit"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.detail", in: app)))
        XCTAssertTrue(item("weizhang.edit", in: app).waitForExistence(timeout: 10), "编辑表单出现")
        XCTAssertTrue(app.navigationBars["编辑举报"].exists)
        let plate = app.textFields["weizhang.form.carNum"]
        XCTAssertTrue(plate.waitForExistence(timeout: 5))
        XCTAssertEqual(plate.value as? String, "粤B11111")
        tapWhenSettled(plate)
        plate.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
        plate.typeText("粤B55555")
        tapWhenSettled(app.buttons["weizhang.edit.save"])
        XCTAssertTrue(waitForToast("success", containing: "已保存修改", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.edit", in: app)))
        attachScreenshot("weizhang-edit-saved-light")
    }

    @MainActor
    func testUsualAddressFillsTheEditForm() {
        let app = launch(.light, scenario: "report-edit-success")
        openDetail(ofReport: 3, in: app)
        tapWhenSettled(app.buttons["weizhang.detail.edit"])
        XCTAssertTrue(item("weizhang.edit", in: app).waitForExistence(timeout: 10), "编辑表单出现")
        attachScreenshot("weizhang-edit-light-standard")

        let usual = app.buttons["weizhang.form.illegalAddr.usual"]
        XCTAssertTrue(scrollUntilHittable(usual, in: app))
        tapWhenSettled(usual)
        XCTAssertTrue(item("weizhang.presets", in: app).waitForExistence(timeout: 10), "常用地址从编辑弹层里升起")
        tapWhenSettled(app.buttons["weizhang.preset.1.use"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.presets", in: app)))
        let address = item("weizhang.form.illegalAddr", in: app)
        waitUntil(address, "value == '示例大道 100 号附近'", "选中的地址写进了正在编辑的表单", timeout: 5)
        XCTAssertTrue(item("weizhang.edit", in: app).exists, "选完常用地址，编辑弹层仍在")
    }

    @MainActor
    func testSubmittingReportDetailHasNoEditButton() {
        let app = launch(.light)
        tapWhenSettled(app.buttons["weizhang.report.4.view"])
        XCTAssertTrue(item("weizhang.detail", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["weizhang.detail.edit"].exists, "提交中的详情没有「编辑」")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("weizhang", appearance, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openDetail 点开待提交里某一条举报的详情，等弹层出现。
    @MainActor
    private func openDetail(ofReport id: Int, in app: XCUIApplication) {
        tapWhenSettled(app.buttons["weizhang.report.\(id).view"])
        XCTAssertTrue(item("weizhang.detail", in: app).waitForExistence(timeout: 10), "详情弹层要出现")
    }
}
