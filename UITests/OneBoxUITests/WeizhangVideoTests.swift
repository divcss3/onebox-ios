import XCTest

/// 违章举报「选视频、上传与识别」的界面测试：夹具回放，不连真实的上游或 OCR 服务，也不提交任何举报。
/// 系统的相册与「文件」选择器跑在别的进程里，测试够不着，所以夹具模式的菜单里多一个「示例视频」：
/// 它是 App 包里自带的几 KB 小视频（`Fixtures/weizhang/sample-drive.mp4`），选它走的是和真实来源同一条上传与识别的路。
/// 真实的相册与「文件」来源只能在真机上验收。
final class WeizhangVideoTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 选视频的入口

    @MainActor
    func testPickerMenuOffersEverySource() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.new", in: app).waitForExistence(timeout: 12))
        XCTAssertFalse(item("weizhang.new.hint", in: app).exists, "没选视频时不再摆提示文案")
        let pick = app.buttons["weizhang.pick"]
        XCTAssertEqual(pick.label, "选择视频")
        attachScreenshot("weizhang-new-empty-light-standard")

        tapWhenSettled(pick)
        XCTAssertTrue(app.buttons["照片与视频"].waitForExistence(timeout: 5), "相册来源")
        XCTAssertTrue(app.buttons["文件"].exists, "「文件」来源")
        XCTAssertTrue(app.buttons["示例视频"].exists, "夹具模式多出来的示例来源")
        attachScreenshot("weizhang-new-menu-light-standard")
    }

    // MARK: 选好之后

    @MainActor
    func testSampleVideoIsUploadedAndRecognizedLight() {
        let app = launch(.light, .standard)
        pickSample(in: app)

        XCTAssertEqual(item("weizhang.new.fileName", in: app).label, "sample-drive.mp4")
        XCTAssertEqual(item("weizhang.new.fileSize", in: app).label, "4.3 KB")
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15), "上传完成")
        XCTAssertEqual(item("weizhang.new.recognition.message", in: app).label, "已识别时间和位置，请核对")
        XCTAssertTrue(item("weizhang.new.player", in: app).exists, "选好视频就有播放器")
        XCTAssertTrue(waitForLabel(item("weizhang.new.readout.time", in: app), contains: "2026-12-06 08:11:30"))
        XCTAssertTrue(item("weizhang.new.readout.place", in: app).label.contains("经度 113.5，纬度 22.5"))
        XCTAssertTrue(app.buttons["weizhang.new.recognizeCurrent"].exists, "可以在当前进度重新识别")
        XCTAssertEqual(item("weizhang.new.readout.place.raw", in: app).label, "OCR 读到：E113.5000 N22.5000")
        XCTAssertFalse(app.buttons["weizhang.pick"].exists, "选了视频，选择按钮就收起：要换先放弃")
        XCTAssertFalse(item("weizhang.new.hint", in: app).exists)
        attachScreenshot("weizhang-new-video-light-standard")
    }

    @MainActor
    func testSampleVideoDark() {
        let app = launch(.dark, .standard)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(waitForLabel(item("weizhang.new.readout.time", in: app), contains: "2026-12-06 08:11:30"))
        attachScreenshot("weizhang-new-video-dark-standard")
    }

    @MainActor
    func testSampleVideoAccessibilityXL() {
        let app = launch(.light, .xl)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(waitForLabel(item("weizhang.new.readout.time", in: app), contains: "2026-12-06 08:11:30"))
        attachScreenshot("weizhang-new-video-light-xl")
        // 大字下文件名、放弃按钮与两个状态行要折行，而不是互相挤压：滚下去再看一眼识别的读数。
        XCTAssertTrue(scroll(to: item("weizhang.new.readout.place.raw", in: app), in: app))
        attachScreenshot("weizhang-new-video-light-xl-readouts")
    }

    // MARK: 进行中

    @MainActor
    func testWorkingStates() {
        let app = launch(.light, .standard, scenario: "intake-working")
        pickSample(in: app)

        let progress = item("weizhang.new.upload.progress", in: app)
        XCTAssertTrue(progress.waitForExistence(timeout: 12), "分片还没传完，显示进度条")
        XCTAssertEqual(item("weizhang.new.upload.text", in: app).label, "0%（0 B / 4.3 KB）")
        XCTAssertTrue(item("weizhang.new.recognition.working", in: app).exists, "识别还在等 OCR")
        XCTAssertEqual(item("weizhang.new.recognition.working", in: app).label, "正在识别画面里的时间和位置…")
        XCTAssertTrue(item("weizhang.new.player", in: app).waitForExistence(timeout: 10), "播放器不等识别读完")
        XCTAssertFalse(item("weizhang.new.readout.time", in: app).exists, "还没有读数")
        attachScreenshot("weizhang-new-working-light-standard")
    }

    // MARK: 失败与缺项

    @MainActor
    func testRecognitionFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "recognize-failed")
        pickSample(in: app)

        let reason = item("weizhang.new.recognition.error", in: app)
        XCTAssertTrue(reason.waitForExistence(timeout: 15))
        XCTAssertEqual(reason.label, "OCR 服务暂时不可用", "服务器自己的解释原样显示")
        XCTAssertTrue(app.buttons["weizhang.new.recognition.retry"].exists)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 10), "上传不受识别失败的牵连")
        XCTAssertFalse(item("weizhang.new.readout.time", in: app).exists)
        XCTAssertTrue(item("weizhang.new.player", in: app).exists, "读不出只是 OCR 的事，视频照样能播")
        attachScreenshot("weizhang-new-recognition-failed-light-standard")
    }

    @MainActor
    func testPartialReadingSaysWhatIsMissing() {
        let app = launch(.light, .standard, scenario: "recognize-partial")
        pickSample(in: app)

        let summary = item("weizhang.new.recognition.message", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        XCTAssertEqual(summary.label, "已识别时间，没有识别出位置，可在地图上点选")
        XCTAssertTrue(item("weizhang.new.readout.place", in: app).label.contains("没有识别出"))
        attachScreenshot("weizhang-new-partial-light-standard")
    }

    @MainActor
    func testNothingReadSaysSo() {
        let app = launch(.light, .standard, scenario: "recognize-empty")
        pickSample(in: app)

        let summary = item("weizhang.new.recognition.message", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        XCTAssertEqual(summary.label, "没有识别出时间和位置，请手动填写，也可在地图上点选")
        XCTAssertTrue(item("weizhang.new.readout.time", in: app).label.contains("没有识别出"))
        XCTAssertTrue(item("weizhang.new.readout.place", in: app).label.contains("没有识别出"))
        XCTAssertFalse(item("weizhang.new.readout.time.raw", in: app).exists, "原文是空的就不多占一行")
    }

    @MainActor
    func testUploadFailureShowsTheServerReason() {
        let app = launch(.light, .standard, scenario: "upload-chunk-rejected")
        pickSample(in: app)

        let reason = item("weizhang.new.upload.error", in: app)
        XCTAssertTrue(reason.waitForExistence(timeout: 15))
        XCTAssertEqual(reason.label, "第 1 片的大小不对")
        XCTAssertTrue(app.buttons["weizhang.new.upload.retry"].exists)
        XCTAssertTrue(
            item("weizhang.new.recognition.message", in: app).waitForExistence(timeout: 10), "识别不受上传失败的牵连")
        attachScreenshot("weizhang-new-upload-failed-light-standard")
    }

    @MainActor
    func testUploadRefusedByTheServerShowsTheReason() {
        let app = launch(.light, .standard, scenario: "upload-create-failed")
        pickSample(in: app)

        let reason = item("weizhang.new.upload.error", in: app)
        XCTAssertTrue(reason.waitForExistence(timeout: 15))
        XCTAssertEqual(reason.label, "服务器的磁盘空间不足")
    }

    // MARK: 放弃

    @MainActor
    func testGivingUpNeedsTwoTaps() {
        let app = launch(.light, .standard)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))

        let giveUp = app.buttons["weizhang.new.giveUp"]
        XCTAssertEqual(giveUp.label, "放弃这个视频")
        tapWhenSettled(giveUp)
        XCTAssertEqual(giveUp.label, "确认放弃", "第一下只是问一声")
        XCTAssertTrue(app.buttons["weizhang.new.giveUp.cancel"].exists)
        XCTAssertTrue(item("weizhang.new.fileName", in: app).exists, "还没确认，视频还在")
        attachScreenshot("weizhang-new-giveup-confirm-light-standard")

        tapWhenSettled(app.buttons["weizhang.new.giveUp.cancel"])
        XCTAssertEqual(giveUp.label, "放弃这个视频", "取消之后回到原样")
        XCTAssertFalse(app.buttons["weizhang.new.giveUp.cancel"].exists)

        tapWhenSettled(giveUp)
        tapWhenSettled(giveUp)
        waitUntilGone(item("weizhang.new.fileName", in: app), "确认之后视频就没了")
        XCTAssertTrue(app.buttons["weizhang.pick"].waitForExistence(timeout: 5), "选择按钮回来了")
        XCTAssertTrue(item("weizhang.new", in: app).exists)
    }

    @MainActor
    func testGivingUpConfirmationDark() {
        let app = launch(.dark, .standard)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))

        tapWhenSettled(app.buttons["weizhang.new.giveUp"])
        XCTAssertTrue(app.buttons["weizhang.new.giveUp.cancel"].waitForExistence(timeout: 5))
        attachScreenshot("weizhang-new-giveup-confirm-dark-standard")
    }

    @MainActor
    func testGivingUpConfirmationAccessibilityXL() {
        let app = launch(.light, .xl)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))

        tapWhenSettled(app.buttons["weizhang.new.giveUp"])
        XCTAssertTrue(app.buttons["weizhang.new.giveUp.cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["weizhang.new.giveUp"].isHittable, "大字下两个按钮都要点得到")
        XCTAssertTrue(app.buttons["weizhang.new.giveUp.cancel"].isHittable)
        attachScreenshot("weizhang-new-giveup-confirm-light-xl")
    }

    @MainActor
    func testGivingUpWhileWorkingStopsEverything() {
        let app = launch(.light, .standard, scenario: "intake-working")
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.progress", in: app).waitForExistence(timeout: 12))

        tapWhenSettled(app.buttons["weizhang.new.giveUp"])
        tapWhenSettled(app.buttons["weizhang.new.giveUp"])

        waitUntilGone(item("weizhang.new.upload.progress", in: app), "放弃之后不再显示上传进度")
        XCTAssertTrue(app.buttons["weizhang.pick"].waitForExistence(timeout: 5))
    }

    // MARK: 离开

    @MainActor
    func testLeavingAsksOnceAVideoIsChosen() {
        let app = launch(.light, .standard)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))

        tapWhenSettled(app.buttons["more.back"])
        XCTAssertTrue(app.buttons["继续编辑"].waitForExistence(timeout: 5), "选了视频就有进展可丢，离开前要先问")
        attachScreenshot("weizhang-new-leave-dialog-light-standard")
        app.buttons["继续编辑"].tap()
        XCTAssertTrue(item("weizhang.new.fileName", in: app).waitForExistence(timeout: 5), "选继续编辑就还在这一页")
    }

    @MainActor
    func testLeavingDoesNotAskWithoutAVideo() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("weizhang.new", in: app).waitForExistence(timeout: 12))

        tapWhenSettled(app.navigationBars.buttons["更多"])

        XCTAssertTrue(app.buttons["more.tool.files"].waitForExistence(timeout: 10), "没有可丢的东西，直接回到应用列表")
        XCTAssertFalse(app.buttons["继续编辑"].exists)
    }

    @MainActor
    func testSwitchingTabsKeepsTheChosenVideoWithoutAsking() {
        let app = launch(.light, .standard)
        pickSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15))

        tapWhenSettled(app.tabBars.buttons["基金"])
        XCTAssertTrue(item("tool.fund.root", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["继续编辑"].exists, "切到别的标签并不丢东西，不用问")

        tapWhenSettled(app.tabBars.buttons["更多"])
        XCTAssertTrue(item("weizhang.new.fileName", in: app).waitForExistence(timeout: 5), "切回来选好的视频还在")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("weizhang", appearance, size, scenario: scenario)
    }

    /// pickSample 从「选择视频」菜单里选夹具模式多出来的示例视频。
    @MainActor
    private func pickSample(in app: XCUIApplication) {
        tapWhenSettled(app.buttons["weizhang.pick"])
        tapWhenSettled(app.buttons["示例视频"])
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// scroll 往上滑到元素进入视野（最多 12 次）：惰性栈里没滚到的元素可能还没造出来，所以先要求它存在。
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication) -> Bool {
        var tries = 0
        while !(element.exists && element.isHittable), tries < 12 {
            app.swipeUp()
            tries += 1
        }
        return element.exists && element.isHittable
    }

    /// waitForLabel 等一个元素的读法里出现某段话：读数是识别完才来的，不是一出现就有。
    @MainActor
    private func waitForLabel(_ element: XCUIElement, contains text: String, timeout: TimeInterval = 15) -> Bool {
        let matches = expectation(for: NSPredicate(format: "label CONTAINS %@", text), evaluatedWith: element)
        return XCTWaiter().wait(for: [matches], timeout: timeout) == .completed
    }
}
