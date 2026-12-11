import XCTest

/// 违章举报「播放与截图、地图选点、表单与保存」的界面测试：夹具回放，不连真实的上游、OCR 或地图服务，也不提交任何举报。
/// 视频、车牌图都是 App 包里自带的小文件（见 `docs/ios.md`）：系统的相册与「文件」选择器跑在别的进程里，测试够不着。
/// 保存时夹具按请求体里的内容决定回什么（`Fixtures/routes.json` 里的 `body_contains`）：车牌或位置对不上就回 400，
/// 所以「保存成功」本身就证明了请求体里带着该带的东西。
final class WeizhangFormTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 页面的样子

    @MainActor
    func testPanelLocationAndFormLight() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)

        XCTAssertTrue(item("weizhang.new.player", in: app).exists, "播放器")
        waitUntil(item("weizhang.new.time", in: app), "label CONTAINS ' / 0:0'", "读到视频长度之后，时间行写「现在 / 总长」", timeout: 10)
        XCTAssertTrue(item("weizhang.new.clipSummary", in: app).label.hasPrefix("起点 0:00.0 · 终点 0:0"))
        attachScreenshot("weizhang-form-video-light-standard")

        let capture = app.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(capture, in: app))
        XCTAssertEqual(capture.label, "截取当前画面（0/3）")
        XCTAssertTrue(item("weizhang.new.shotSlot.1", in: app).exists, "还没截的几格写着第几张")
        attachScreenshot("weizhang-form-panel-light-standard")

        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        dragPage(in: app, up: true)
        XCTAssertEqual(item("weizhang.location.caption", in: app).label, "广东省深圳市示例区示例大道 88 号附近", "识别出来的位置")
        XCTAssertTrue((map.value as? String ?? "").hasPrefix("缩放级别 "), "地图自己说现在的缩放级别")
        attachScreenshot("weizhang-form-map-light-standard")

        let carNum = app.textFields["weizhang.form.carNum"]
        XCTAssertTrue(scrollUntilHittable(carNum, in: app))
        XCTAssertEqual(carNum.value as? String, "粤B", "车牌从「粤B」开头")
        XCTAssertEqual(
            app.textFields["weizhang.form.illegalTime"].value as? String, "2026-12-06 08:11:30", "识别出的时间填进违法时间")
        attachScreenshot("weizhang-form-fields-light-standard")

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        XCTAssertTrue(save.isEnabled, "视频传完了就能点保存")
        attachScreenshot("weizhang-form-footer-light-standard")
    }

    @MainActor
    func testFormDark() {
        let app = launch(.dark, .standard)
        prepareVideo(in: app)
        attachScreenshot("weizhang-form-video-dark-standard")

        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        dragPage(in: app, up: true)
        attachScreenshot("weizhang-form-map-dark-standard")

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        tapWhenSettled(save)
        XCTAssertTrue(item("weizhang.new.problems", in: app).waitForExistence(timeout: 5))
        dragPage(in: app, up: true)
        attachScreenshot("weizhang-form-problems-dark-standard")
    }

    @MainActor
    func testFormAccessibilityXL() {
        let app = launch(.light, .xl)
        prepareVideo(in: app)
        attachScreenshot("weizhang-form-video-light-xl")

        let capture = app.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(capture, in: app))
        XCTAssertTrue(capture.isHittable, "大字下截图按钮也要点得到")
        attachScreenshot("weizhang-form-panel-light-xl")

        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        attachScreenshot("weizhang-form-map-light-xl")

        let carNum = app.textFields["weizhang.form.carNum"]
        XCTAssertTrue(scrollUntilHittable(carNum, in: app))
        attachScreenshot("weizhang-form-fields-light-xl")

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        tapWhenSettled(save)
        XCTAssertTrue(item("weizhang.new.problems", in: app).waitForExistence(timeout: 5))
        dragPage(in: app, up: true)
        attachScreenshot("weizhang-form-problems-light-xl")
    }

    // MARK: 地图选点

    @MainActor
    func testTappingTheMapPicksThatPlace() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        dragPage(in: app, up: true)
        let caption = item("weizhang.location.caption", in: app)
        waitUntil(caption, "label == '广东省深圳市示例区示例大道 88 号附近'", "识别出来的位置先摆在说明行里", timeout: 10)

        map.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()

        waitUntil(
            caption, "label == '广东省深圳市示例区示例路与示例大道交叉口附近'", "点哪里就把那里的地址写在说明行里", timeout: 10)
        attachScreenshot("weizhang-map-picked-light-standard")
    }

    @MainActor
    func testDraggingTheMapDoesNotScrollThePageOrPickAPlace() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        dragPage(in: app, up: true)
        let caption = item("weizhang.location.caption", in: app)
        waitUntil(caption, "label == '广东省深圳市示例区示例大道 88 号附近'", "识别出来的位置先摆在说明行里", timeout: 10)
        let frameBefore = item("weizhang.map.frame", in: app).frame
        attachScreenshot("weizhang-map-before-drag-light-standard")

        map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))

        // 手指在地图上拖，页面不跟着滚，也不算点选。
        XCTAssertEqual(item("weizhang.map.frame", in: app).frame.minY, frameBefore.minY, accuracy: 1, "页面没有滚")
        XCTAssertEqual(caption.label, "广东省深圳市示例区示例大道 88 号附近", "拖动不是点选")
        attachScreenshot("weizhang-map-after-drag-light-standard")
    }

    @MainActor
    func testPinchingTheMapChangesTheZoom() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let map = item("weizhang.map", in: app)
        XCTAssertTrue(scrollUntilHittable(map, in: app))
        dragPage(in: app, up: true)
        let before = map.value as? String ?? ""
        XCTAssertTrue(before.hasPrefix("缩放级别 "))

        map.pinch(withScale: 2.5, velocity: 1)

        waitUntil(map, "value != '\(before)'", "两指张开之后放大了，缩放级别随之变化", timeout: 5)
        let after = Int((map.value as? String ?? "").replacingOccurrences(of: "缩放级别 ", with: "")) ?? 0
        let was = Int(before.replacingOccurrences(of: "缩放级别 ", with: "")) ?? 0
        XCTAssertGreaterThan(after, was, "张开是放大")
        attachScreenshot("weizhang-map-zoomed-light-standard")
    }

    @MainActor
    func testMapFailureOffersARetry() {
        let app = launch(.light, .standard, scenario: "map-failed")
        prepareVideo(in: app)
        let failed = item("weizhang.map.failed", in: app)
        XCTAssertTrue(scrollUntilHittable(failed, in: app))
        dragPage(in: app, up: true)
        XCTAssertTrue(app.buttons["weizhang.map.retry"].exists)
        attachScreenshot("weizhang-map-failed-light-standard")
    }

    // MARK: 截图

    @MainActor
    func testCapturingShotsFillsTheSlotsAndTheViewerShowsOne() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let capture = app.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(capture, in: app))
        waitUntil(capture, "isEnabled == true", "播放器就绪之后才能截图", timeout: 10)

        captureShots(3, in: app)

        XCTAssertEqual(capture.label, "截取当前画面（3/3）")
        XCTAssertFalse(capture.isEnabled, "截满了就不能再截")
        XCTAssertTrue(item("weizhang.new.shotsFull", in: app).exists)
        attachScreenshot("weizhang-shots-full-light-standard")

        tapWhenSettled(app.buttons["weizhang.new.shot.2"])
        XCTAssertTrue(item("weizhang.new.shotViewer", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("weizhang.new.shotLarge", in: app).exists)
        attachScreenshot("weizhang-shot-viewer-light-standard")

        // 对着放大的截图核对车牌：弹层里就能放进车牌图去识别。
        tapWhenSettled(app.buttons["weizhang.new.shotLarge.plate.samplePlate"])
        let result = item("weizhang.new.plate.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(result.label.contains("粤B11111") && result.label.contains("蓝牌"), "识别结果带着车牌与类型的名称：\(result.label)")
        attachScreenshot("weizhang-shot-viewer-plate-light-standard")
        tapWhenSettled(app.buttons["weizhang.new.shotLarge.close"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.new.shotViewer", in: app)))

        tapWhenSettled(app.buttons["weizhang.new.shot.2.delete"])
        waitUntil(capture, "label == '截取当前画面（2/3）'", "删掉一张之后又能截了", timeout: 5)
        XCTAssertTrue(capture.isEnabled)
        XCTAssertTrue(item("weizhang.new.shotSlot.3", in: app).exists, "空出来的格子补在最后")
    }

    @MainActor
    func testShotViewerDarkAndXL() {
        let dark = launch(.dark, .standard)
        prepareVideo(in: dark)
        let capture = dark.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(capture, in: dark))
        waitUntil(capture, "isEnabled == true", "播放器就绪之后才能截图", timeout: 10)
        captureShots(2, in: dark)
        attachScreenshot("weizhang-shots-two-dark-standard")
        tapWhenSettled(dark.buttons["weizhang.new.shot.2"])
        XCTAssertTrue(item("weizhang.new.shotViewer", in: dark).waitForExistence(timeout: 5))
        attachScreenshot("weizhang-shot-viewer-dark-standard")
        dark.terminate()

        let xl = launch(.light, .xl)
        prepareVideo(in: xl)
        let xlCapture = xl.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(xlCapture, in: xl))
        waitUntil(xlCapture, "isEnabled == true", "播放器就绪之后才能截图", timeout: 10)
        captureShots(2, in: xl)
        let xlShot = xl.buttons["weizhang.new.shot.2"]
        XCTAssertTrue(scrollUntilHittable(xlShot, in: xl), "字放大后格子在视野外，滚到能点")
        tapWhenSettled(xlShot)
        XCTAssertTrue(item("weizhang.new.shotViewer", in: xl).waitForExistence(timeout: 5))
        XCTAssertTrue(xl.buttons["weizhang.new.shotLarge.close"].isHittable)
        attachScreenshot("weizhang-shot-viewer-light-xl")
    }

    // MARK: 播放控制

    @MainActor
    func testPlayerControlsMoveAndMarkTheClip() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let time = item("weizhang.new.time", in: app)
        waitUntil(time, "label CONTAINS ' / 0:0'", "读到视频长度", timeout: 10)
        let forward = app.buttons["weizhang.new.nudgeForward"]
        XCTAssertTrue(scrollUntilHittable(forward, in: app))
        waitUntil(forward, "isEnabled == true", "播放器就绪之后才能操作", timeout: 10)
        XCTAssertEqual(forward.label, "右 0.5s")
        XCTAssertEqual(app.buttons["weizhang.new.nudgeBack"].label, "左 0.5s")

        tapWhenSettled(forward)
        tapWhenSettled(forward)
        waitUntil(time, "label BEGINSWITH '0:01.0 / '", "往右微调两次是一秒", timeout: 5)

        tapWhenSettled(app.buttons["weizhang.new.markStart"])
        XCTAssertTrue(
            item("weizhang.new.clipSummary", in: app).label.hasPrefix("起点 0:01.0 · 终点 0:0"), "把现在设为起点，起止点的说明跟着变")
        attachScreenshot("weizhang-clip-marked-light-standard")
    }

    // MARK: 保存

    @MainActor
    func testSavingWithMissingThingsListsTheProblems() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        XCTAssertFalse(item("weizhang.new.problems", in: app).exists, "点保存之前不提示缺什么")

        tapWhenSettled(save)

        let problems = item("weizhang.new.problems", in: app)
        XCTAssertTrue(problems.waitForExistence(timeout: 5))
        XCTAssertTrue(problems.label.contains("还有几项没有完成："))
        XCTAssertTrue(problems.label.contains("需要截取 3 张图片（已有 0 张）"))
        XCTAssertTrue(problems.label.contains("请填写违法地址"))
        XCTAssertEqual(item("weizhang.form.illegalAddr.error", in: app).label, "请填写违法地址", "输入框自己也标出缺的这一项")
        dragPage(in: app, up: true)
        attachScreenshot("weizhang-save-problems-light-standard")
    }

    @MainActor
    func testSavingSendsTheRecognizedPlate() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        fillEverything(in: app)

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        attachScreenshot("weizhang-save-ready-light-standard")
        tapWhenSettled(save)

        XCTAssertTrue(waitForToast("success", containing: "已保存，将在 ", in: app), "夹具只在请求体带着识别出的车牌时才回成功")
        XCTAssertTrue(item("weizhang.new.hint", in: app).waitForExistence(timeout: 10), "保存好就回到没选视频的样子")
        XCTAssertTrue(app.buttons["weizhang.tab.local"].isSelected)
        attachScreenshot("weizhang-saved-light-standard")
    }

    @MainActor
    func testTheTappedPlaceIsWhatGetsSubmitted() {
        let app = launch(.light, .standard, scenario: "report-save-tapped")
        prepareVideo(in: app)
        fillEverything(in: app, tapTheMap: true)

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        tapWhenSettled(save)

        XCTAssertTrue(
            waitForToast("success", containing: "已保存，将在 ", in: app), "夹具只在请求体里是点选位置的 WGS-84 坐标时才回成功")
    }

    @MainActor
    func testSaveFailureKeepsTheForm() {
        let app = launch(.light, .standard, scenario: "report-create-failed")
        prepareVideo(in: app)
        fillEverything(in: app)

        let save = app.buttons["weizhang.new.save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        tapWhenSettled(save)

        XCTAssertTrue(waitForToast("error", containing: "视频的上传记录已经过期或不存在", in: app), "服务器自己的解释原样显示")
        XCTAssertTrue(item("weizhang.new.fileName", in: app).exists, "没存成，视频与填好的内容都还在")
        XCTAssertEqual(app.textFields["weizhang.form.carNum"].value as? String, "粤B11111")
        XCTAssertTrue(save.isEnabled, "可以再点一次")
        attachScreenshot("weizhang-save-failed-light-standard")
    }

    // MARK: 车牌

    @MainActor
    func testPlateImageFillsThePlateAndType() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let carNum = app.textFields["weizhang.form.carNum"]
        XCTAssertTrue(scrollUntilHittable(carNum, in: app))
        XCTAssertTrue(app.buttons["weizhang.form.carNum.photos"].exists, "相册入口")
        XCTAssertEqual(carNum.value as? String, "粤B")

        tapWhenSettled(app.buttons["weizhang.form.carNum.samplePlate"])

        waitUntil(carNum, "value == '粤B11111'", "识别出的车牌填进输入框", timeout: 10)
        attachScreenshot("weizhang-plate-recognized-light-standard")
    }

    // MARK: 地址是一行字

    @MainActor
    func testTheAddressStaysOnOneLine() {
        let app = launch(.light, .standard)
        prepareVideo(in: app)
        let address = item("weizhang.form.illegalAddr", in: app)
        XCTAssertTrue(scrollUntilHittable(address, in: app))
        tapWhenSettled(address)
        address.typeText("示例路\n88 号")

        waitUntil(address, "value == '示例路 88 号'", "换行键在地址里只算一个空格，地址仍是一行", timeout: 5)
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

    /// prepareVideo 选好示例视频，等上传完、识别的时间读出来：之后表单里有识别填进去的内容。
    @MainActor
    private func prepareVideo(in app: XCUIApplication) {
        pickWeizhangSample(in: app)
        XCTAssertTrue(item("weizhang.new.upload.done", in: app).waitForExistence(timeout: 15), "上传完成")
        waitUntil(
            item("weizhang.new.readout.time", in: app), "label CONTAINS '2026-12-06 08:11:30'", "识别出视频里的时间", timeout: 15
        )
    }

    /// captureShots 连截 `count` 张：每截一张往右挪一格，几张取自不同的时刻。
    /// 数截了几张看截取按钮上的计数、不看格子：格子在按钮下面，字放大后还在视野外，惰性网格里没滚进视野的格子不在无障碍树里。
    @MainActor
    private func captureShots(_ count: Int, in app: XCUIApplication) {
        let capture = app.buttons["weizhang.new.capture"]
        for number in 1...count {
            tapWhenSettled(capture)
            waitUntil(capture, "label BEGINSWITH '截取当前画面（\(number)/'", "第 \(number) 张截下来了", timeout: 10)
            if number < count { tapWhenSettled(app.buttons["weizhang.new.nudgeForward"]) }
        }
    }

    /// fillEverything 按页面从上到下把保存要的东西填齐：三张截图、（可选）在地图上点一下、示例车牌图、一个常用违法地址。
    @MainActor
    private func fillEverything(in app: XCUIApplication, tapTheMap: Bool = false) {
        let capture = app.buttons["weizhang.new.capture"]
        XCTAssertTrue(scrollUntilHittable(capture, in: app))
        waitUntil(capture, "isEnabled == true", "播放器就绪之后才能截图", timeout: 10)
        captureShots(3, in: app)

        if tapTheMap {
            let map = item("weizhang.map", in: app)
            XCTAssertTrue(scrollUntilHittable(map, in: app))
            dragPage(in: app, up: true)
            map.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
            waitUntil(
                item("weizhang.location.caption", in: app), "label == '广东省深圳市示例区示例路与示例大道交叉口附近'",
                "点选的位置查到了地址", timeout: 10)
        }

        let samplePlate = app.buttons["weizhang.form.carNum.samplePlate"]
        XCTAssertTrue(scrollUntilHittable(samplePlate, in: app))
        tapWhenSettled(samplePlate)
        waitUntil(
            app.textFields["weizhang.form.carNum"], "value == '粤B11111'", "识别出的车牌填进输入框", timeout: 10)

        let usual = app.buttons["weizhang.form.illegalAddr.usual"]
        XCTAssertTrue(scrollUntilHittable(usual, in: app))
        tapWhenSettled(usual)
        tapWhenSettled(app.buttons["weizhang.preset.2.use"])
        XCTAssertTrue(waitForDisappearance(of: item("weizhang.presets", in: app)))
    }
}
