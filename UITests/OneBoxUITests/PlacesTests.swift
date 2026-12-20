import UIKit
import XCTest

/// 「地点」页的界面测试：数据来自夹具（`Fixtures/places/`，合成的 13 个条目、3 个地点，与服务器的接口同一个样子），
/// 走的是真实的接口层与模型，不连任何服务器；地图是系统自带的 Apple 地图。
/// 断言守的是入口与底部导航栏的收放、读取中与失败与空库的样子、地图上的气泡与四个悬浮按钮（右上角的收藏与「查看全部」，右下角的定位与搜索）、
/// 手机上筛的词与问服务器的词、照片列表与年份按钮、详情页的手势与 EXIF、视频的播放；
/// 样子由截图交给人看（`node scripts/ios.mjs screenshots`）。
///
/// 夹具里三个地点（`places.bubble.<编号>`）：示例公园（南山区，5 项，含 1 段视频）、示例码头（滨海区，4 项）、示例山顶（龙岗区，4 项）；
/// 「现在」固定在 2026-12-17 20:00，最新的一张（101，示例公园）是「今天 15:58」。
final class PlacesTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let park = "places.bubble.spot-park"
    private static let pier = "places.bubble.spot-pier"
    private static let peak = "places.bubble.spot-peak"

    // MARK: 入口与底部导航栏

    @MainActor
    func testOpeningFromMoreHidesTheTabBarAndGoingBackBringsItBack() {
        let app = launchShell()
        tapWhenSettled(app.tabBars.firstMatch.buttons["更多"])
        let entry = app.buttons["more.tool.places"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "「更多」里应当有「地点」")
        tapWhenSettled(entry)

        XCTAssertTrue(root(app).waitForExistence(timeout: 30), "点「地点」就推入它")
        waitUntilTabBarGone(app, "进入「地点」后底部导航栏要收起")
        XCTAssertTrue(waitForBubbles(app), "地图上应当有照片气泡")
        attachScreenshot("places-map-via-more-light-standard")

        app.buttons["places.back"].tap()
        XCTAssertTrue(app.buttons["more.tool.places"].waitForExistence(timeout: 10), "返回后回到「更多」的列表")
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5), "回到「更多」后底部导航栏恢复")
        XCTAssertTrue(app.tabBars.firstMatch.isHittable)
    }

    @MainActor
    func testOtherToolsInMoreKeepTheTabBar() {
        let app = launchShell()
        tapWhenSettled(app.tabBars.firstMatch.buttons["更多"])
        tapWhenSettled(app.buttons["more.tool.files"])
        XCTAssertTrue(app.descendants(matching: .any)["tool.files.root"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.firstMatch.isHittable, "只有「地点」收起底部导航栏，别的应用照旧")
    }

    // MARK: 读取中、失败、空库、地名排队

    @MainActor
    func testLoadingShowsAPlaceholderInsteadOfAMap() {
        let app = launch(.light, .standard, scenario: "places-loading")
        XCTAssertTrue(loadingPlaceholder(app).waitForExistence(timeout: 15), "地点表还没回来时显示骨架")
        XCTAssertFalse(app.descendants(matching: .any)["places.map"].exists, "读到之前不画地图")
        XCTAssertFalse(app.buttons["places.search"].exists, "也没有悬浮按钮")
        attachScreenshot("places-loading-light-standard")
    }

    @MainActor
    func testFailureShowsTheServersWordsAndARetryButton() {
        let app = launch(.light, .standard, scenario: "places-failed")
        XCTAssertTrue(app.staticTexts["地点没能加载"].waitForExistence(timeout: 20), "读取失败给出标题")
        XCTAssertTrue(app.staticTexts["影像库暂时读不到"].exists, "带着服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists, "有重试按钮")
        XCTAssertFalse(app.descendants(matching: .any)["places.map"].exists)
        attachScreenshot("places-failed-light-standard")
        app.terminate()

        let large = launch(.dark, .xl, scenario: "places-failed")
        XCTAssertTrue(large.staticTexts["地点没能加载"].waitForExistence(timeout: 20))
        XCTAssertTrue(large.buttons["重试"].isHittable, "最大字号下重试仍点得到")
        attachScreenshot("places-failed-dark-xl")
    }

    @MainActor
    func testAnEmptyLibraryExplainsWhatToDo() {
        let app = launch(.light, .standard, scenario: "places-empty")
        XCTAssertTrue(app.staticTexts["还没有照片"].waitForExistence(timeout: 20), "空库给出提示")
        XCTAssertTrue(
            app.staticTexts["影像库里还没有带位置的照片。在电脑上整理好并同步到服务器之后，这里就会出现。"].exists, "并说明照片从哪来")
        XCTAssertFalse(app.descendants(matching: .any)["places.map"].exists)
        attachScreenshot("places-empty-light-standard")
    }

    @MainActor
    func testPlacesWithoutNamesYetAreCalledUnnamed() {
        let app = launch(.light, .standard, scenario: "places-naming")
        XCTAssertTrue(waitForBubbles(app), "地名还在排队时照片也先显示出来")
        let park = app.descendants(matching: .any)[Self.park]
        XCTAssertTrue(park.waitForExistence(timeout: 10))
        XCTAssertEqual(park.label, "未命名地点，5 项")
        attachScreenshot("places-naming-light-standard")

        tapWhenSettled(park)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["未命名地点"].exists, "标题退回「未命名地点」")
    }

    // MARK: 地图

    @MainActor
    func testMapShowsThreeBubblesAndTheFourButtons() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        for (identifier, label) in [
            (Self.park, "示例公园 (南山区)，5 项"), (Self.pier, "示例码头 (滨海区)，4 项"),
            (Self.peak, "示例山顶 (龙岗区)，4 项"),
        ] {
            let bubble = app.descendants(matching: .any)[identifier]
            XCTAssertTrue(bubble.waitForExistence(timeout: 15), "地图上应当有 \(identifier)")
            XCTAssertEqual(bubble.label, label)
        }
        XCTAssertEqual(bubbles(app).count, 3, "三个地点相隔远，没有被合成一个气泡")
        XCTAssertTrue(app.buttons["places.favorites"].exists, "右上角有「我的收藏」")
        XCTAssertTrue(app.buttons["places.locate"].exists, "右下角有定位按钮")
        XCTAssertTrue(app.buttons["places.search"].exists, "右下角有搜索按钮")
        XCTAssertFalse(app.buttons["places.viewAll"].exists, "没在搜索时没有「查看全部」")
        XCTAssertFalse(app.textFields["places.search.field"].exists, "搜索默认收成一个圆钮，没有输入框")
        XCTAssertFalse(app.descendants(matching: .any)["places.locationDot"].exists, "没点定位就没有蓝点")
        let banned = app.buttons.matching(
            NSPredicate(
                format: "label CONTAINS '图层' OR label CONTAINS '地图类型' OR label CONTAINS '卫星' OR label CONTAINS '设备'"))
        XCTAssertEqual(banned.count, 0, "没有图层或地图类型的切换，也没有设备切换")

        let favorites = app.buttons["places.favorites"].frame
        let locate = app.buttons["places.locate"].frame
        let search = app.buttons["places.search"].frame
        XCTAssertLessThan(favorites.minY, app.frame.height * 0.2, "「我的收藏」在上方")
        XCTAssertGreaterThan(favorites.midX, app.frame.width * 0.8, "「我的收藏」在右上角")
        XCTAssertGreaterThanOrEqual(favorites.width, 44)
        XCTAssertEqual(favorites.midY, app.buttons["places.back"].frame.midY, accuracy: 6, "「我的收藏」与返回键在同一行")

        XCTAssertGreaterThan(search.minY, app.frame.height * 0.7, "搜索按钮在下方")
        XCTAssertGreaterThan(search.midX, app.frame.width * 0.7, "搜索按钮在右边")
        XCTAssertGreaterThanOrEqual(search.width, 44)
        XCTAssertLessThan(locate.maxY, search.minY, "定位按钮在搜索按钮的上方")
        XCTAssertEqual(locate.midX, search.midX, accuracy: 4, "两个钮在右下角同一列")
        XCTAssertLessThanOrEqual(search.minY - locate.maxY, 24, "紧挨着搜索按钮")
        XCTAssertGreaterThanOrEqual(locate.width, 44)

        let bubble = bubbles(app).firstMatch.frame
        XCTAssertGreaterThanOrEqual(bubble.width, 76, "气泡是相册地图那样的大卡片，不是小头像：\(bubble)")
        attachScreenshot("places-map-light-standard")
    }

    @MainActor
    func testFavoritesButtonOpensAnEmptyListAtFirst() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        tapWhenSettled(app.buttons["places.favorites"])
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点右上角的爱心进入收藏列表")
        XCTAssertTrue(app.navigationBars["我的收藏"].exists, "标题是「我的收藏」")
        XCTAssertTrue(app.staticTexts["这里还没有收藏"].waitForExistence(timeout: 5), "一张也没收藏时说一句")
        XCTAssertFalse(app.buttons["places.favoritesFilter"].exists, "列表页的右上角不再有收藏开关")
        XCTAssertEqual(yearButtons(app).count, 0, "没有条目就没有年份按钮")
        attachScreenshot("places-favorites-empty-light-standard")
        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app), "从收藏列表返回地图")
    }

    @MainActor
    func testMapDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(waitForBubbles(app))
        attachScreenshot("places-map-dark-standard")
    }

    @MainActor
    func testMapLargestText() {
        let app = launch(.light, .xl)
        XCTAssertTrue(waitForBubbles(app))
        XCTAssertTrue(app.buttons["places.search"].isHittable, "最大字号下搜索按钮仍点得到")
        XCTAssertTrue(app.buttons["places.locate"].isHittable, "最大字号下定位按钮仍点得到")
        XCTAssertTrue(app.buttons["places.favorites"].isHittable, "最大字号下「我的收藏」仍点得到")
        attachScreenshot("places-map-light-xl")
    }

    @MainActor
    func testLocateLightsUpTheBlueDot() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        app.buttons["places.locate"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["places.locationDot"].waitForExistence(timeout: 10), "定位后地图上出现蓝点")
        Thread.sleep(forTimeInterval: 1.6)
        attachScreenshot("places-locate-light-standard")
    }

    @MainActor
    func testLocateRefusedSaysSoAndLightsNothing() {
        let denied = launch(.light, .standard, scenario: "places-locate-denied")
        XCTAssertTrue(waitForBubbles(denied))
        denied.buttons["places.locate"].tap()
        XCTAssertTrue(waitForToast("error", containing: "没有定位权限", in: denied), "没允许定位时弹出原因")
        XCTAssertFalse(denied.descendants(matching: .any)["places.locationDot"].exists, "没定位到就没有蓝点")
        attachScreenshot("places-locate-denied-light-standard")
        denied.terminate()

        let failed = launch(.light, .standard, scenario: "places-locate-failed")
        XCTAssertTrue(waitForBubbles(failed))
        failed.buttons["places.locate"].tap()
        XCTAssertTrue(waitForToast("error", containing: "暂时定位不到", in: failed), "系统定不出来时也说一声")
    }

    // MARK: 搜索：手机上就能筛的词

    @MainActor
    func testSearchByPlaceNameKeepsOnlyThatPlace() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))

        tapWhenSettled(app.buttons["places.search"])
        let field = app.textFields["places.search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "点搜索按钮展开成输入框")
        XCTAssertFalse(app.buttons["places.search"].exists, "展开后圆钮变成了输入框")
        attachScreenshot("places-search-open-light-standard")

        field.typeText("示例码头")
        dismissKeyboardTip(app)
        let pier = app.descendants(matching: .any)[Self.pier]
        XCTAssertTrue(pier.waitForExistence(timeout: 10), "按地点名搜，留下的是示例码头的气泡")
        waitUntilGone(app.descendants(matching: .any)[Self.park], "不匹配的气泡随着输入立刻消失")
        waitUntilGone(app.descendants(matching: .any)[Self.peak], "不匹配的气泡随着输入立刻消失")
        XCTAssertEqual(pier.label, "示例码头 (滨海区)，4 项")
        XCTAssertTrue(app.buttons["places.viewAll"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.4)
        let topBottom = app.buttons["places.back"].frame.maxY
        for bubble in bubbles(app).allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(
                bubble.frame.minY, topBottom - 2, "镜头摆好后，命中的气泡整个露在顶部按钮下面：\(bubble.frame)")
        }
        attachScreenshot("places-search-place-light-standard")

        XCTAssertTrue(app.buttons["places.search.clear"].exists, "有内容时输入框里有清除键")
        app.buttons["places.search.clear"].tap()
        XCTAssertEqual((field.value as? String).flatMap { $0 == Self.placeholder ? "" : $0 }, "", "一键清空")
        XCTAssertTrue(app.descendants(matching: .any)[Self.park].waitForExistence(timeout: 10), "清空后三个气泡都回来了")
        XCTAssertEqual(bubbles(app).count, 3)

        app.buttons["places.search.close"].tap()
        XCTAssertTrue(app.buttons["places.search"].waitForExistence(timeout: 5), "收起后又是右下角的一个圆钮")
        XCTAssertFalse(field.exists)
        XCTAssertFalse(app.buttons["places.viewAll"].exists, "收起搜索同时清掉筛选")
    }

    @MainActor
    func testYearAndKindWordsCombineOnThePhone() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        search(app, "2025")
        waitUntil(
            app.descendants(matching: .any)[Self.pier], "label == '示例码头 (滨海区)，1 项'", "只看 2025 年：示例码头只剩 1 项",
            timeout: 10)
        XCTAssertEqual(app.descendants(matching: .any)[Self.park].label, "示例公园 (南山区)，2 项")
        XCTAssertEqual(app.descendants(matching: .any)[Self.peak].label, "示例山顶 (龙岗区)，2 项")
        let viewAll = app.buttons["places.viewAll"]
        XCTAssertTrue(viewAll.waitForExistence(timeout: 5))
        XCTAssertEqual(viewAll.label, "查看全部，5 项")

        let field = app.textFields["places.search.field"]
        field.tap()
        field.typeText(" 视频")
        waitUntilGone(app.descendants(matching: .any)[Self.park], "再加「视频」：2025 年的视频只有示例山顶的一段", timeout: 10)
        XCTAssertEqual(app.descendants(matching: .any)[Self.peak].label, "示例山顶 (龙岗区)，1 项")
        waitUntil(viewAll, "label == '查看全部，1 项'", "合计 1 项")

        tapWhenSettled(viewAll)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["2025 视频"].exists, "标题是搜索词")
        XCTAssertEqual(cells(app).count, 1)
        XCTAssertTrue(app.buttons["places.cell.112"].exists, "就是那一段视频")
    }

    @MainActor
    func testSearchingFavoritesKeepsOnlyTheFavorites() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        app.buttons["places.viewer.favorite"].tap()
        waitUntil(app.buttons["places.viewer.favorite"], "label == '取消收藏'", "先收藏最新的一张")
        closeViewerWithBackButton(app)
        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app))

        search(app, "收藏")
        waitUntilGone(app.descendants(matching: .any)[Self.pier], "只剩有收藏的地方", timeout: 10)
        XCTAssertEqual(app.descendants(matching: .any)[Self.park].label, "示例公园 (南山区)，1 项")
        XCTAssertTrue(app.buttons["places.viewAll"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1.4)
        attachScreenshot("places-search-favorites-light-standard")
    }

    @MainActor
    func testBubbleCoverFollowsItsOwnLatestItemWhenTheMatchesChange() {
        let app = launch(.light, .standard)
        // 先进示例公园的网格再回来：它每一张的缩略图都进了内存缓存，气泡换封面时新封面是现成的。
        // 缩略图的状态不认条目时，气泡就是在这种时候继续画着上一张（地图上缩放几次，气泡与点开后的列表就对不上）。
        openGrid(app)
        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app), "从网格返回地图")
        let park = app.descendants(matching: .any)[Self.park]
        XCTAssertTrue(park.waitForExistence(timeout: 10))

        // 镜头一挪，按气泡的无障碍框取点会落在地图底色上（量到过），所以不取点，数整屏里有多少像素是某张图的天空。
        let newest = waitForSky { $0.orange >= Self.skyThreshold }
        XCTAssertGreaterThanOrEqual(newest.orange, Self.skyThreshold, "封面是最新的一张（101），夕阳的橙色天空：\(newest)")
        XCTAssertLessThan(newest.teal, Self.skyNoise, "这时还没有青绿色的天空：\(newest)")

        search(app, "视频")
        waitUntil(park, "label == '示例公园 (南山区)，1 项'", "只剩那一段视频（103）", timeout: 10)
        let video = waitForSky { $0.teal >= Self.skyThreshold }
        XCTAssertGreaterThanOrEqual(video.teal, Self.skyThreshold, "封面换成了那一段视频（103），青绿的天空：\(video)")
        XCTAssertLessThan(video.orange, Self.skyNoise, "不能还画着上一张（101）的橙色天空：\(video)")
        attachScreenshot("places-bubble-cover-light-standard")
    }

    // MARK: 搜索：问服务器的词

    @MainActor
    func testSemanticSearchAsksTheServerAndKeepsTheMatches() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        let favorites = app.buttons["places.favorites"]
        let heartBefore = favorites.frame
        XCTAssertFalse(app.buttons["places.viewAll"].exists, "没搜索时右上角只有爱心")

        search(app, "dock")
        let viewAll = app.buttons["places.viewAll"]
        XCTAssertTrue(viewAll.waitForExistence(timeout: 15), "服务器答完之后右上角多出「查看全部」")
        XCTAssertEqual(viewAll.label, "查看全部，3 项", "读作「查看全部」加数量")
        waitUntilGone(app.descendants(matching: .any)[Self.park], "服务器只命中示例码头的三项", timeout: 10)
        waitUntilGone(app.descendants(matching: .any)[Self.peak], "服务器只命中示例码头的三项", timeout: 10)
        XCTAssertEqual(app.descendants(matching: .any)[Self.pier].label, "示例码头 (滨海区)，3 项")
        Thread.sleep(forTimeInterval: 1.4)  // 合体的过渡与镜头飞过去
        let merged = viewAll.frame
        let heart = favorites.frame
        XCTAssertEqual(merged.midY, heart.midY, accuracy: 3, "和爱心在同一行")
        // 爱心的左边用右边减去它固定的 44 点宽度（`Metrics.minTapTarget`）算：失败时把几个框都打出来，方便对照。
        let gap = (heart.maxX - 44) - merged.maxX
        XCTAssertTrue(
            (-1...16).contains(gap), "紧挨着爱心、合成一组：间隔 \(gap)，查看全部 \(merged)，爱心 \(heart)，原位 \(heartBefore)")
        XCTAssertEqual(heart.maxX, heartBefore.maxX, accuracy: 2, "爱心留在原位，「查看全部」是从它左边长出来的")
        attachScreenshot("places-viewall-light-standard")

        tapWhenSettled(viewAll)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点「查看全部」进入照片列表")
        XCTAssertTrue(app.navigationBars["dock"].exists, "标题是搜索词")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(
            cells(app).allElementsBoundByIndex.map(\.identifier),
            ["places.cell.104", "places.cell.105", "places.cell.106"], "三项都在，新的在前")
        XCTAssertEqual(yearButtons(app).count, 0, "三项都在一年里，不显示年份按钮")
        waitUntilGone(app.keyboards.firstMatch, "进入列表后键盘收起", timeout: 8)
        attachScreenshot("places-viewall-list-light-standard")

        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app), "从列表返回地图")
        XCTAssertTrue(app.buttons["places.viewAll"].exists, "搜索还在，「查看全部」也还在")
        Thread.sleep(forTimeInterval: 1.0)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "返回时键盘不会自己弹出来")

        app.buttons["places.search.close"].tap()
        waitUntilGone(app.buttons["places.viewAll"], "收起搜索同时清掉筛选，「查看全部」收回去")
        XCTAssertTrue(app.buttons["places.favorites"].exists)
    }

    @MainActor
    func testAMatchedVideoShowsItsRangesAndStartsAtTheFirstOne() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        search(app, "dock")
        tapWhenSettled(app.buttons["places.viewAll"])
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10))
        let video = app.buttons["places.cell.106"]
        XCTAssertEqual(video.label.hasPrefix("视频，0:12，"), true, "命中的视频仍读作视频加时长：\(video.label)")
        attachScreenshot("places-ranges-grid-light-standard")

        tapWhenSettled(video)
        let ranges = app.descendants(matching: .any)["places.viewer.ranges"]
        XCTAssertTrue(ranges.waitForExistence(timeout: 10), "详情里有命中进度条")
        XCTAssertEqual(ranges.label, "与搜索相符的片段：0:02 到 0:05、0:08 到 0:10")
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-ranges-viewer-light-standard")

        tapWhenSettled(app.buttons["places.viewer.play"])
        let time = app.staticTexts["places.player.time"]
        XCTAssertTrue(time.waitForExistence(timeout: 20), "下载完视频后盖上播放器")
        waitUntil(time, "label == '0:02'", "一开始就停在命中的第一段（第 2 秒）", timeout: 20)
        XCTAssertEqual(app.staticTexts["places.player.length"].label, "0:12")
        attachScreenshot("places-ranges-player-light-standard")
    }

    @MainActor
    func testSearchWithNothingFoundSaysSo() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        search(app, "zzzz")
        XCTAssertTrue(
            app.descendants(matching: .any)["places.noResult"].waitForExistence(timeout: 15), "什么也搜不到时给一句提示")
        XCTAssertEqual(bubbles(app).count, 0)
        XCTAssertFalse(app.buttons["places.viewAll"].exists)
        attachScreenshot("places-search-empty-light-standard")

        app.buttons["places.search.close"].tap()
        XCTAssertTrue(app.buttons["places.search"].waitForExistence(timeout: 5), "收起后又是右下角的一个圆钮")
        XCTAssertFalse(app.descendants(matching: .any)["places.noResult"].exists, "收起搜索同时清掉筛选")
        XCTAssertTrue(waitForBubbles(app))
    }

    @MainActor
    func testSearchFailureShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "places-search-unavailable")
        XCTAssertTrue(waitForBubbles(app))
        search(app, "dock")
        let failure = app.descendants(matching: .any)["places.searchFailure"]
        XCTAssertTrue(failure.waitForExistence(timeout: 15), "服务器答不上来时说明原因")
        XCTAssertEqual(failure.label, "搜索暂时用不了：连不上 llama-server：模型还没有启动")
        XCTAssertEqual(bubbles(app).count, 0, "不能假装搜到了")
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-search-failed-light-standard")

        // 改成手机上就能筛的词，不再问服务器，提示随之消失。
        let field = app.textFields["places.search.field"]
        app.buttons["places.search.clear"].tap()
        field.tap()
        field.typeText("示例山顶")
        waitUntilGone(failure, "手机上就能筛的词不需要服务器，失败提示收掉", timeout: 10)
        XCTAssertTrue(app.descendants(matching: .any)[Self.peak].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSearchResultsDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        XCTAssertTrue(waitForBubbles(dark))
        search(dark, "dock")
        XCTAssertTrue(dark.buttons["places.viewAll"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.4)
        attachScreenshot("places-viewall-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        XCTAssertTrue(waitForBubbles(large))
        search(large, "dock")
        let viewAll = large.buttons["places.viewAll"]
        XCTAssertTrue(viewAll.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.4)
        XCTAssertTrue(viewAll.isHittable, "最大字号下「查看全部」仍点得到")
        XCTAssertGreaterThanOrEqual(
            viewAll.staticTexts["查看全部"].frame.width, 70, "最大字号下四个字都显示全，没有被截成「查看…」")
        XCTAssertTrue(large.buttons["places.favorites"].isHittable, "最大字号下爱心仍点得到")
        attachScreenshot("places-viewall-light-xl")
    }

    // MARK: 网格

    @MainActor
    func testTappingABubbleOpensTheGridWithoutTheTabBar() {
        let app = launch(.light, .standard)
        openGrid(app)
        XCTAssertTrue(app.navigationBars["示例公园 (南山区)"].exists, "标题是地点名加区")
        waitUntilTabBarGone(app, "网格页也不显示底部导航栏")

        XCTAssertEqual(
            cells(app).allElementsBoundByIndex.map(\.identifier),
            ["places.cell.101", "places.cell.102", "places.cell.103", "places.cell.111", "places.cell.110"],
            "示例公园的五项，新的在前")
        let first = cells(app).element(boundBy: 0).frame
        let second = cells(app).element(boundBy: 1).frame
        XCTAssertEqual(first.width, first.height, accuracy: 1, "每一格是正方形")
        XCTAssertEqual(second.minX - first.maxX, 2, accuracy: 1.5, "格子之间是紧凑等距的 2 pt")
        let video = app.buttons["places.cell.103"]
        XCTAssertEqual(video.label, "视频，0:12，11月2日 18:30", "视频的格子读作「视频，时长，时间」")
        XCTAssertEqual(app.buttons["places.cell.101"].label, "照片，今天 15:58")
        XCTAssertEqual(app.buttons["places.cell.111"].label, "照片，2025年6月18日 11:45", "跨年的带年份")
        attachScreenshot("places-grid-light-standard")

        XCTAssertFalse(app.buttons["places.favoritesFilter"].exists, "收藏开关搬到了地图首页，列表页右上角没有它")
        XCTAssertFalse(app.buttons["places.favorites"].exists, "首页右上角的爱心不跟着进列表页")
        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app), "从网格返回地图")
        waitUntilTabBarGone(app, "回到地图仍然没有底部导航栏")
    }

    @MainActor
    func testGridDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        openGrid(dark)
        attachScreenshot("places-grid-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        openGrid(large)
        attachScreenshot("places-grid-light-xl")
    }

    @MainActor
    func testGridOffersYearButtonsAndFilters() {
        let app = launch(.light, .standard)
        openGrid(app)
        let all = app.buttons["places.year.all"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "示例公园的照片跨两个年份，底部有年份按钮")
        XCTAssertTrue(all.isSelected, "默认看全部")
        let y2026 = app.buttons["places.year.2026"]
        let y2025 = app.buttons["places.year.2025"]
        XCTAssertTrue(y2026.exists && y2025.exists, "两个年份的按钮都在")
        XCTAssertLessThan(all.frame.minX, y2026.frame.minX, "「全部」在最前")
        XCTAssertLessThan(y2026.frame.minX, y2025.frame.minX, "年份由新到旧")
        XCTAssertGreaterThan(all.frame.minY, app.frame.height * 0.75, "年份按钮浮在底部")
        XCTAssertEqual(
            (all.frame.minX + y2025.frame.maxX) / 2, app.frame.midX, accuracy: 4, "按钮排不满一屏时整排居中")
        XCTAssertGreaterThanOrEqual(all.frame.height, 44, "按钮再小，点按范围也不小于 44 pt")
        XCTAssertLessThan(all.frame.maxY, app.frame.height - 4, "按钮在底部安全区之上")
        XCTAssertTrue(cells(app).element(boundBy: 0).label.contains("今天 15:58"), "全部：最新的一张在最前")
        attachScreenshot("places-grid-years-light-standard")

        tapWhenSettled(y2025)
        waitUntil(y2025, "isSelected == true", "点哪个年份，哪个就亮起来")
        XCTAssertFalse(all.isSelected)
        XCTAssertEqual(
            cells(app).allElementsBoundByIndex.map(\.identifier), ["places.cell.111", "places.cell.110"],
            "只剩 2025 年拍的两张")

        tapWhenSettled(y2026)
        waitUntil(y2026, "isSelected == true", "换成 2026 年")
        XCTAssertEqual(
            cells(app).allElementsBoundByIndex.map(\.identifier),
            ["places.cell.101", "places.cell.102", "places.cell.103"], "2026 年拍的三项，新的在前")
        XCTAssertFalse(app.buttons["places.month.all"].exists, "列表只按年份分：2026 年跨 11 月与 12 月，也没有月份按钮")
        attachScreenshot("places-grid-year-light-standard")

        tapWhenSettled(all)
        waitUntil(all, "isSelected == true", "回到全部")
        XCTAssertEqual(cells(app).count, 5, "回到全部，五张都在")
    }

    @MainActor
    func testGridYearButtonsScrollWhenThereAreManyYears() {
        let app = launch(.light, .standard, scenario: "places-many-years")
        openGrid(app)
        let all = app.buttons["places.year.all"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "十多个年份也有年份按钮")
        XCTAssertTrue(all.isSelected, "默认看全部")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 5), "默认看全部，条目都在")
        let oldest = app.buttons["places.year.2014"]
        XCTAssertTrue(oldest.waitForExistence(timeout: 5), "最旧的年份按钮也在，只是在屏幕外")
        XCTAssertGreaterThan(oldest.frame.minX, app.frame.maxX, "一屏放不下十多个按钮，最旧的还在屏幕外")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: all.frame.midY / app.frame.height))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: all.frame.midY / app.frame.height))
        for _ in 0..<4 {
            if oldest.frame.maxX <= app.frame.maxX { break }
            start.press(forDuration: 0.05, thenDragTo: end)
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertLessThanOrEqual(oldest.frame.maxX, app.frame.maxX, "向左滑到最旧的年份")
        attachScreenshot("places-grid-many-years-light-standard")
        tapWhenSettled(oldest)
        waitUntil(oldest, "isSelected == true", "点哪个年份，哪个就亮起来")
        XCTAssertEqual(
            cells(app).allElementsBoundByIndex.map(\.identifier), ["places.cell.113"], "2014 年只拍了一张")
    }

    // MARK: 详情页

    @MainActor
    func testViewerShowsTheTitleCapsuleScrubberAndOnlyTheHeartAction() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)

        let title = app.buttons["places.viewer.title"]
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.label, "示例公园 (南山区)，今天 15:58", "胶囊里是地点名与拍摄时间")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 6, "胶囊标题在正中")
        let back = app.buttons["places.viewer.back"]
        XCTAssertLessThan(back.frame.midX, app.frame.width * 0.25, "返回键在左上角")
        XCTAssertGreaterThanOrEqual(back.frame.width, 44)

        XCTAssertTrue(app.descendants(matching: .any)["places.viewer.scrubber"].exists, "底部有缩略图条")
        let heart = app.buttons["places.viewer.favorite"]
        XCTAssertTrue(heart.exists)
        XCTAssertGreaterThan(heart.frame.midX, app.frame.width * 0.75, "爱心在右上角")
        XCTAssertLessThan(heart.frame.midY, app.frame.height * 0.2, "爱心在右上角")
        XCTAssertEqual(heart.frame.midY, back.frame.midY, accuracy: 4, "爱心与返回键在同一行")
        XCTAssertEqual(
            app.frame.maxX - heart.frame.maxX, back.frame.minX - app.frame.minX, accuracy: 4, "爱心与返回键左右对称")
        XCTAssertGreaterThanOrEqual(heart.frame.width, 44)
        XCTAssertEqual(heart.frame.width, back.frame.width, accuracy: 1, "爱心与返回键是一样大的两个圆")
        XCTAssertLessThan(
            title.frame.maxX, heart.frame.minX, "胶囊标题不压到爱心：\(title.frame) \(heart.frame)")

        // 右上角只有爱心；底部只有缩略图条，没有按钮；也没有分享、编辑、删除、信息按钮。只看详情页自己的控件，不算盖在它后面的网格。
        let viewer = app.descendants(matching: .any)["places.viewer"]
        let topRight = viewer.buttons.allElementsBoundByIndex.filter {
            $0.frame.midX > app.frame.width * 0.6 && $0.frame.midY < app.frame.height * 0.2
        }
        XCTAssertEqual(topRight.map(\.identifier), ["places.viewer.favorite"], "详情页右上角只有爱心")
        let bottom = viewer.buttons.allElementsBoundByIndex.filter {
            $0.frame.midY > app.frame.height * 0.75 && !$0.identifier.hasPrefix("places.viewer.thumb.")
        }
        XCTAssertEqual(bottom.map(\.identifier), [], "底部只有缩略图条，没有别的按钮")
        let banned = viewer.buttons.matching(
            NSPredicate(
                format: "label CONTAINS '分享' OR label CONTAINS '编辑' OR label CONTAINS '删除' OR label CONTAINS '更多操作'"))
        XCTAssertEqual(banned.count, 0)
        let actions = viewer.buttons.allElementsBoundByIndex.map(\.identifier).filter {
            !$0.hasPrefix("places.viewer.thumb.")
        }
        XCTAssertEqual(
            Set(actions), ["places.viewer.back", "places.viewer.title", "places.viewer.favorite"],
            "详情页的按钮只有返回、胶囊标题（点开信息）与爱心：\(actions)")
        XCTAssertTrue(photo.exists)
        attachScreenshot("places-viewer-light-standard")
    }

    @MainActor
    func testViewerDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        _ = openViewer(dark)
        attachScreenshot("places-viewer-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        _ = openViewer(large)
        let back = large.buttons["places.viewer.back"]
        let heart = large.buttons["places.viewer.favorite"]
        let title = large.buttons["places.viewer.title"]
        XCTAssertEqual(heart.frame.width, back.frame.width, accuracy: 1, "最大字号下爱心与返回键仍是一样大的两个圆")
        XCTAssertLessThan(back.frame.maxX, title.frame.minX, "最大字号下标题胶囊不压到返回键：\(back.frame) \(title.frame)")
        XCTAssertLessThan(title.frame.maxX, heart.frame.minX, "最大字号下标题胶囊不压到爱心：\(title.frame) \(heart.frame)")
        attachScreenshot("places-viewer-light-xl")
    }

    @MainActor
    func testHeartTogglesTheFavoriteAndTheFavoritesListSeesIt() {
        let app = launch(.light, .standard)
        openGrid(app)
        let firstID = cells(app).element(boundBy: 0).identifier
        XCTAssertEqual(firstID, "places.cell.101")
        _ = openViewer(app, grid: false)

        let heart = app.buttons["places.viewer.favorite"]
        XCTAssertEqual(heart.label, "收藏")
        XCTAssertEqual(heart.value as? String, "未收藏", "第一张默认没收藏")
        heart.tap()
        waitUntil(heart, "label == '取消收藏'", "点爱心后变成实心的「取消收藏」")
        XCTAssertEqual(heart.value as? String, "已收藏")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-viewer-favorited-light-standard")

        closeViewerWithBackButton(app)
        backButton(app).tap()
        XCTAssertTrue(waitForBubbles(app), "回到地图")
        tapWhenSettled(app.buttons["places.favorites"])
        XCTAssertTrue(app.buttons[firstID].waitForExistence(timeout: 10), "收藏过的这一张出现在「我的收藏」里")
        XCTAssertEqual(cells(app).count, 1)
        attachScreenshot("places-favorites-light-standard")

        // 再取消：在收藏列表里打开它、点一次实心的爱心。
        tapWhenSettled(app.buttons[firstID])
        let again = app.buttons["places.viewer.favorite"]
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        XCTAssertEqual(again.label, "取消收藏")
        again.tap()
        waitUntil(again, "label == '收藏'", "再点一次取消收藏")
        XCTAssertTrue(app.descendants(matching: .any)["places.viewer"].exists, "取消收藏不会把详情页关掉")

        // 关掉详情页：这一张从收藏列表里消失。
        closeViewerWithBackButton(app)
        waitUntilGone(app.buttons[firstID], "取消收藏的这一张离开「我的收藏」")
        XCTAssertTrue(app.staticTexts["这里还没有收藏"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTappingThePhotoEntersImmersiveBlackAndTappingAgainRestores() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        let corner = CGPoint(x: 6, y: 6)
        let light = screenColor(at: corner)
        XCTAssertGreaterThan(light.red, 200, "常规态是浅色背景：\(light)")

        photo.tap()
        waitUntilGone(app.buttons["places.viewer.back"], "单击大图，控件全部隐藏")
        XCTAssertFalse(app.buttons["places.viewer.favorite"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["places.viewer.scrubber"].exists)
        Thread.sleep(forTimeInterval: 0.6)
        let black = screenColor(at: corner)
        XCTAssertLessThan(black.red + black.green + black.blue, 4, "沉浸态背景是纯黑 #000000：\(black)")
        attachScreenshot("places-viewer-immersive-light-standard")

        photo.tap()
        XCTAssertTrue(app.buttons["places.viewer.back"].waitForExistence(timeout: 5), "再单击恢复控件")
        XCTAssertTrue(app.buttons["places.viewer.favorite"].exists)
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertGreaterThan(screenColor(at: corner).red, 200, "背景恢复成浅色")
    }

    @MainActor
    func testTitleTapOpensTheExifCardFromTheServerAndTappingOutsideClosesIt() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        tapWhenSettled(app.buttons["places.viewer.title"])

        let card = app.descendants(matching: .any)["places.exif"]
        XCTAssertTrue(card.waitForExistence(timeout: 15), "点胶囊标题弹出 EXIF 卡片")
        XCTAssertEqual(app.staticTexts["places.exif.camera"].label, "Apple iPhone 16 Pro Max")
        XCTAssertEqual(app.staticTexts["places.exif.format"].label, "HEIC")
        XCTAssertEqual(app.staticTexts["places.exif.lens"].label, "iPhone 16 Pro Max back triple camera 6.765mm f/1.78")
        XCTAssertEqual(app.staticTexts["places.exif.resolution"].label, "12 MP · 4032 × 3024 · 2.4 MB")
        let parameters = app.descendants(matching: .any)["places.exif.parameters"].label
        for part in ["ISO 80", "24 mm", "0 ev", "ƒ1.8", "1/120 s"] {
            XCTAssertTrue(parameters.contains(part), "拍摄参数里应当有 \(part)：\(parameters)")
        }
        XCTAssertLessThan(card.frame.height, app.frame.height * 0.45, "是半屏以下的卡片，不是整页")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-exif-light-standard")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        waitUntilGone(card, "点遮罩收起 EXIF 卡片")
        XCTAssertTrue(app.buttons["places.viewer.title"].waitForExistence(timeout: 5), "仍停在详情页")
    }

    @MainActor
    func testExifOfANightShotAndABareFileFollowTheirOwnReadings() {
        let night = launch(.light, .standard)
        openGrid(night, bubble: Self.peak)
        tapWhenSettled(night.buttons["places.cell.107"])
        XCTAssertTrue(night.buttons["places.viewer.title"].waitForExistence(timeout: 10))
        tapWhenSettled(night.buttons["places.viewer.title"])
        XCTAssertTrue(night.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 15))
        let parameters = night.descendants(matching: .any)["places.exif.parameters"].label
        for part in ["ISO 1600", "0.6 ev", "3.5 s"] {
            XCTAssertTrue(parameters.contains(part), "夜景的参数里应当有 \(part)：\(parameters)")
        }
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-exif-night-light-standard")
        night.terminate()

        let bare = launch(.light, .standard)
        openGrid(bare)
        tapWhenSettled(bare.buttons["places.cell.110"])
        XCTAssertTrue(bare.buttons["places.viewer.title"].waitForExistence(timeout: 10))
        tapWhenSettled(bare.buttons["places.viewer.title"])
        XCTAssertTrue(bare.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 15))
        XCTAssertEqual(bare.staticTexts["places.exif.camera"].label, "未知设备", "什么机型也没写")
        XCTAssertFalse(bare.staticTexts["places.exif.lens"].exists, "没有镜头信息就不画那一行")
        XCTAssertFalse(bare.descendants(matching: .any)["places.exif.parameters"].exists, "五项参数都没有就整行不画")
        XCTAssertEqual(bare.staticTexts["places.exif.resolution"].label, "292 KB")
        attachScreenshot("places-exif-bare-light-standard")
    }

    @MainActor
    func testExifFailureSaysWhyAndOffersARetry() {
        let app = launch(.light, .standard, scenario: "places-info-failed")
        _ = openViewer(app)
        tapWhenSettled(app.buttons["places.viewer.title"])
        XCTAssertTrue(app.staticTexts["信息没能读出来"].waitForExistence(timeout: 15), "读不出来给出标题")
        XCTAssertTrue(app.staticTexts["原件的信息读不出来"].exists, "带着服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["places.exif"].exists)
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-exif-failed-light-standard")
    }

    @MainActor
    func testSwipingUpOpensTheExifCardAndDraggingItDownClosesIt() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        photo.swipeUp()
        let card = app.descendants(matching: .any)["places.exif"]
        XCTAssertTrue(card.waitForExistence(timeout: 15), "在大图上往上滑弹出 EXIF 卡片")
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-exif-swipe-light-standard")

        let handle = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        handle.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        waitUntilGone(card, "把卡片往下拖收起它")
    }

    @MainActor
    func testExifCardInDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        _ = openViewer(dark)
        tapWhenSettled(dark.buttons["places.viewer.title"])
        XCTAssertTrue(dark.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-exif-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        _ = openViewer(large)
        tapWhenSettled(large.buttons["places.viewer.title"])
        XCTAssertTrue(large.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-exif-light-xl")
    }

    @MainActor
    func testPinchingPhotoZoomsAndSwipingDownReturnsToTheGridAfterZoomingOut() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        photo.pinch(withScale: 2.4, velocity: 1)
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-viewer-zoomed-light-standard")

        let viewer = app.descendants(matching: .any)["places.viewer"]
        let title = app.buttons["places.viewer.title"]
        let titleBefore = title.label
        // 放大时往下拖是在画面里平移，不收起详情；左右拖也不换页。
        let down = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        down.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78)))
        XCTAssertTrue(viewer.exists, "放大时往下拖不收起")
        XCTAssertEqual(title.label, titleBefore, "放大时拖动不换页")

        photo.pinch(withScale: 0.2, velocity: -1)
        Thread.sleep(forTimeInterval: 0.8)  // 缩回 1 倍的弹簧
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        from.press(forDuration: 0.05, thenDragTo: to)
        waitUntilGone(viewer, "缩回 1 倍后再往下滑收回网格")
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].exists, "回到网格")
    }

    @MainActor
    func testSwipingDownReturnsToTheGrid() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        from.press(forDuration: 0.05, thenDragTo: to)
        waitUntilGone(app.descendants(matching: .any)["places.viewer"], "往下滑收回网格")
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].exists, "回到网格")
        XCTAssertTrue(cells(app).firstMatch.isHittable)
    }

    /// 慢慢拖一小段、停住再松手：距离与速度都不够关闭，照片要弹回原位，背景恢复成不透明。
    @MainActor
    func testShortSlowDragSnapsBackToTheSamePlace() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        let title = app.buttons["places.viewer.title"]
        let label = title.label
        let before = photo.frame

        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.8)  // 弹回去的动画

        XCTAssertTrue(app.descendants(matching: .any)["places.viewer"].exists, "距离与速度都不够，仍停在详情页")
        XCTAssertEqual(title.label, label, "还是同一张")
        let after = photo.frame
        XCTAssertEqual(after.minX, before.minX, accuracy: 2, "弹回原来的位置：\(before) → \(after)")
        XCTAssertEqual(after.minY, before.minY, accuracy: 2, "弹回原来的位置：\(before) → \(after)")
        XCTAssertEqual(after.width, before.width, accuracy: 2, "弹回原来的大小：\(before) → \(after)")
        XCTAssertEqual(after.height, before.height, accuracy: 2, "弹回原来的大小：\(before) → \(after)")
        XCTAssertGreaterThan(screenColor(at: CGPoint(x: 6, y: 6)).red, 200, "背景弹回成不透明的浅色")
        XCTAssertTrue(app.buttons["places.viewer.back"].isHittable, "控件一起回来")

        // 同样慢地拖得更远就该收回网格：证明上面那次确实拖动过，只是没够到。
        let far = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        from.press(forDuration: 0.05, thenDragTo: far, withVelocity: .slow, thenHoldForDuration: 0.4)
        waitUntilGone(app.descendants(matching: .any)["places.viewer"], "拖过 130 点再停住松手，收回网格")
    }

    @MainActor
    func testBackButtonReturnsToTheGrid() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        closeViewerWithBackButton(app)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].exists)
    }

    @MainActor
    func testSwipingLeftAndRightPagesThroughThePhotos() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        let title = app.buttons["places.viewer.title"]
        let first = title.label

        photo.swipeLeft()
        waitUntil(title, "label != '\(first)'", "往左滑是下一张")
        let second = title.label
        XCTAssertEqual(second, "示例公园 (南山区)，昨天 09:20", "下一张是 102")
        attachScreenshot("places-viewer-next-light-standard")

        app.descendants(matching: .any)["places.viewer.photo"].swipeRight()
        waitUntil(title, "label == '\(first)'", "往右滑回到上一张")
        XCTAssertNotEqual(first, second)

        // 第一张再往右拖：到头了，仍停在第一张。
        app.descendants(matching: .any)["places.viewer.photo"].swipeRight()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(title.label, first, "第一张往右拖是到头")
    }

    @MainActor
    func testScrubberTapJumpsAndDraggingItSwitches() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        let title = app.buttons["places.viewer.title"]
        let first = title.label

        let thumb = app.buttons["places.viewer.thumb.3"]
        tapWhenSettled(thumb)
        waitUntil(title, "label != '\(first)'", "点缩略图直接跳到那一张")
        waitUntil(thumb, "isSelected == true", "被点的缩略图成了当前这张")
        XCTAssertEqual(title.label, "示例公园 (南山区)，2025年6月18日 11:45", "第四张是 111")
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-viewer-scrubber-light-standard")

        let scrubber = app.descendants(matching: .any)["places.viewer.scrubber"]
        let afterTap = title.label
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)))
        waitUntil(title, "label != '\(afterTap)'", "拖动缩略图条，大图跟着换")
    }

    // MARK: 视频

    @MainActor
    func testVideoShowsACoverWithAPlayControlAndPlaysTheDownloadedFile() {
        let app = launch(.light, .standard)
        openGrid(app)
        tapWhenSettled(app.buttons["places.cell.103"])
        let play = app.buttons["places.viewer.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "视频的封面上有播放键")
        XCTAssertFalse(app.descendants(matching: .any)["places.viewer.ranges"].exists, "没搜索时没有命中进度条")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-viewer-video-light-standard")

        play.tap()
        let player = app.descendants(matching: .any)["places.player"]
        XCTAssertTrue(player.waitForExistence(timeout: 10), "点播放键盖上全屏播放器")
        let toggle = app.buttons["places.player.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "下载完视频后出现控制条")
        waitUntil(toggle, "isEnabled == true", "读到长度之后控制条才可用", timeout: 20)
        XCTAssertEqual(app.staticTexts["places.player.length"].label, "0:12")
        XCTAssertEqual(app.staticTexts["places.player.time"].label, "0:00", "没有命中段就从头开始，样例不自动播")
        XCTAssertEqual(toggle.label, "播放")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-player-light-standard")

        toggle.tap()
        waitUntil(toggle, "label == '暂停'", "点播放后变成暂停")
        toggle.tap()
        waitUntil(toggle, "label == '播放'", "再点一下暂停")

        app.buttons["places.player.close"].tap()
        waitUntilGone(player, "点 ✕ 关掉播放器")
        XCTAssertTrue(app.buttons["places.viewer.title"].exists, "回到详情页")
    }

    @MainActor
    func testPlayerInDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        openGrid(dark)
        tapWhenSettled(dark.buttons["places.cell.103"])
        tapWhenSettled(dark.buttons["places.viewer.play"])
        XCTAssertTrue(dark.buttons["places.player.toggle"].waitForExistence(timeout: 25), "下载完视频后出现控制条")
        waitUntil(dark.buttons["places.player.toggle"], "isEnabled == true", "播放器就绪", timeout: 25)
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-player-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        openGrid(large)
        tapWhenSettled(large.buttons["places.cell.103"])
        tapWhenSettled(large.buttons["places.viewer.play"])
        XCTAssertTrue(large.buttons["places.player.toggle"].waitForExistence(timeout: 25), "下载完视频后出现控制条")
        waitUntil(large.buttons["places.player.toggle"], "isEnabled == true", "播放器就绪", timeout: 25)
        XCTAssertTrue(large.buttons["places.player.toggle"].isHittable, "最大字号下播放键仍点得到")
        XCTAssertTrue(large.buttons["places.player.close"].isHittable, "最大字号下关闭键仍点得到")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-player-light-xl")
    }

    /// openReadyPlayer 打开视频 103 的播放器并等它下载、读到长度。
    @MainActor
    private func openReadyPlayer(_ app: XCUIApplication) -> (player: XCUIElement, toggle: XCUIElement) {
        openGrid(app)
        tapWhenSettled(app.buttons["places.cell.103"])
        let play = app.buttons["places.viewer.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "视频的封面上有播放键")
        tapWhenSettled(play)
        let player = app.descendants(matching: .any)["places.player"]
        XCTAssertTrue(player.waitForExistence(timeout: 10), "点播放键盖上全屏播放器")
        let toggle = app.buttons["places.player.toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "下载完视频后出现控制条")
        waitUntil(toggle, "isEnabled == true", "读到长度之后控制条才可用", timeout: 20)
        return (player, toggle)
    }

    /// dragDown 从屏幕上方拖到下方：用坐标而不是元素，放大时那些元素可能已不在无障碍树里。
    @MainActor
    private func dragDown(_ app: XCUIApplication, from: CGFloat = 0.35, to: CGFloat = 0.85) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    @MainActor
    func testDraggingDownWhileVideoPlaysClosesPlayerAndViewerToTheGrid() {
        let app = launch(.light, .standard)
        let (player, toggle) = openReadyPlayer(app)
        toggle.tap()
        waitUntil(toggle, "label == '暂停'", "点播放后变成暂停")

        // 慢慢拖一小段、停住再松手：距离与速度都不够，播放器要弹回原处。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.47))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(player.exists, "拖得不够远，仍停在播放器")
        XCTAssertTrue(toggle.exists, "弹回后控制条还在")

        dragDown(app)
        waitUntilGone(player, "播放中往下滑直接收回网格")
        waitUntilGone(app.descendants(matching: .any)["places.viewer"], "详情页一起关掉")
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].exists, "回到网格")
        XCTAssertTrue(cells(app).firstMatch.isHittable)
    }

    @MainActor
    func testPinchingVideoZoomsAndDoesNotDismissWhileZoomed() {
        let app = launch(.light, .standard)
        let (player, _) = openReadyPlayer(app)
        let surface = app.descendants(matching: .any)["places.player.surface"]
        XCTAssertTrue(surface.waitForExistence(timeout: 10), "播放器里有视频画面")
        surface.pinch(withScale: 2.2, velocity: 1)
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-player-zoomed-light-standard")

        dragDown(app, from: 0.45, to: 0.78)
        XCTAssertTrue(player.exists, "放大时往下拖是在画面里平移，不关播放器")

        surface.pinch(withScale: 0.2, velocity: -1)
        Thread.sleep(forTimeInterval: 0.8)  // 缩回 1 倍的弹簧
        dragDown(app)
        waitUntilGone(player, "缩回 1 倍后往下滑收起播放器")
        waitUntilGone(app.descendants(matching: .any)["places.viewer"], "详情页一起关掉")
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].exists, "回到网格")
    }

    @MainActor
    func testDraggingDownWhileVideoLoadsOrFailsClosesToTheGrid() {
        let slow = launch(.light, .standard, scenario: "places-video-slow")
        openGrid(slow)
        tapWhenSettled(slow.buttons["places.cell.103"])
        tapWhenSettled(slow.buttons["places.viewer.play"])
        XCTAssertTrue(
            slow.descendants(matching: .any)["places.player.loading"].waitForExistence(timeout: 10), "下载时显示载入中")
        dragDown(slow, from: 0.45, to: 0.85)
        waitUntilGone(slow.descendants(matching: .any)["places.player"], "载入中往下滑也能收起")
        waitUntilGone(slow.descendants(matching: .any)["places.viewer"], "详情页一起关掉")
        XCTAssertTrue(slow.descendants(matching: .any)["places.grid"].exists, "回到网格")
        slow.terminate()

        let failed = launch(.light, .standard, scenario: "places-video-failed")
        openGrid(failed)
        tapWhenSettled(failed.buttons["places.cell.103"])
        tapWhenSettled(failed.buttons["places.viewer.play"])
        XCTAssertTrue(failed.staticTexts["视频没能载入"].waitForExistence(timeout: 20), "下载失败给出标题")
        dragDown(failed, from: 0.25, to: 0.8)
        waitUntilGone(failed.descendants(matching: .any)["places.player"], "失败时往下滑也能收起")
        waitUntilGone(failed.descendants(matching: .any)["places.viewer"], "详情页一起关掉")
        XCTAssertTrue(failed.descendants(matching: .any)["places.grid"].exists, "回到网格")
    }

    @MainActor
    func testVideoDownloadFailureSaysWhyAndOffersARetry() {
        let app = launch(.light, .standard, scenario: "places-video-failed")
        openGrid(app)
        tapWhenSettled(app.buttons["places.cell.103"])
        tapWhenSettled(app.buttons["places.viewer.play"])
        XCTAssertTrue(app.staticTexts["视频没能载入"].waitForExistence(timeout: 20), "下载失败给出标题")
        XCTAssertTrue(app.staticTexts["这段视频不存在"].exists, "带着服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        attachScreenshot("places-player-failed-light-standard")

        app.buttons["places.player.close"].tap()
        waitUntilGone(app.descendants(matching: .any)["places.player"], "失败时也能关掉播放器")
    }

    @MainActor
    func testVideoStillDownloadingShowsAProgressHint() {
        let app = launch(.light, .standard, scenario: "places-video-slow")
        openGrid(app)
        tapWhenSettled(app.buttons["places.cell.103"])
        tapWhenSettled(app.buttons["places.viewer.play"])
        XCTAssertTrue(
            app.descendants(matching: .any)["places.player.loading"].waitForExistence(timeout: 10), "下载时显示「正在载入视频…」")
        XCTAssertFalse(app.buttons["places.player.toggle"].exists, "没下载完之前还没有控制条")
        attachScreenshot("places-player-loading-light-standard")
        app.buttons["places.player.close"].tap()
        waitUntilGone(app.descendants(matching: .any)["places.player"], "下载到一半也能关掉")
    }

    // MARK: 辅助

    private static let placeholder = "搜索地点、时间或画面内容"

    /// launch 以夹具模式把「地点」推入「更多」里打开（`-OneBoxOpenTool`）；`scenario` 选夹具里的某一组回答。
    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("places", appearance, size, scenario: scenario)
    }

    /// launchShell 只起外壳：已登录、浅色，停在默认的标签页上，用来测「更多」里的入口。
    @MainActor
    private func launchShell() -> XCUIApplication {
        FailureEvidence.install()
        let app = XCUIApplication()
        app.launchArguments += [
            "-OneBoxFixtureMode", "YES", "-OneBoxSignedIn", "YES", "-OneBoxColorScheme", "light",
        ]
        app.launch()
        return app
    }

    private func root(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tool.places.root"] }

    /// loadingPlaceholder 是读取中的骨架；它的标识符既可能是页面上设的，也可能是骨架自己的，两个都认。
    private func loadingPlaceholder(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'places.loading' OR identifier == 'loadState.loading'")
        ).firstMatch
    }

    /// dismissKeyboardTip 收掉模拟器的键盘第一次打字时弹出的「滑动输入」介绍：它盖在键盘上，截图里什么也看不清。
    @MainActor
    private func dismissKeyboardTip(_ app: XCUIApplication) {
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 1.5) { tip.tap() }
    }

    /// search 点开右下角的搜索按钮、在输入框里打字：地图上的气泡与右上角的「查看全部」随输入实时变化。
    @MainActor
    private func search(_ app: XCUIApplication, _ text: String) {
        tapWhenSettled(app.buttons["places.search"])
        let field = app.textFields["places.search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "点搜索按钮展开成输入框")
        field.typeText(text)
        dismissKeyboardTip(app)
    }

    /// yearButtons 是列表页底部的年份按钮（含「全部」）；只有一个年份时一个也没有。
    @MainActor
    private func yearButtons(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'places.year.'"))
    }

    @MainActor
    private func bubbles(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'places.bubble.'"))
    }

    /// waitForBubbles 等地图上出现第一个气泡：系统地图第一次起来要几秒。
    @MainActor
    private func waitForBubbles(_ app: XCUIApplication, timeout: TimeInterval = 40) -> Bool {
        bubbles(app).firstMatch.waitForExistence(timeout: timeout)
    }

    @MainActor
    private func cells(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'places.cell.'"))
    }

    /// backButton 是导航栏最左边的返回键（它的文字是上一页的标题，每一页不一样）。
    @MainActor
    private func backButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.firstMatch.buttons.element(boundBy: 0)
    }

    @MainActor
    private func waitUntilTabBarGone(_ app: XCUIApplication, _ message: String) {
        let tabBar = app.tabBars.firstMatch
        let gone = NSPredicate(format: "exists == false OR isHittable == false")
        let result = XCTWaiter().wait(for: [expectation(for: gone, evaluatedWith: tabBar)], timeout: 8)
        XCTAssertEqual(result, .completed, message)
    }

    /// openGrid 点开一个气泡（默认示例公园，里面有 5 项、跨两个年份），进入它的网格。
    @MainActor
    private func openGrid(_ app: XCUIApplication, bubble: String = PlacesTests.park) {
        XCTAssertTrue(waitForBubbles(app), "要先有气泡")
        let target = app.descendants(matching: .any)[bubble]
        XCTAssertTrue(target.waitForExistence(timeout: 15), "默认镜头里有 \(bubble)")
        tapWhenSettled(target)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点气泡进入网格")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 10))
    }

    /// openViewer 点开示例公园网格里的第一格（最新的一张：今天 15:58 的照片）并返回大图。
    @MainActor
    @discardableResult
    private func openViewer(_ app: XCUIApplication, grid: Bool = true) -> XCUIElement {
        if grid { openGrid(app) }
        tapWhenSettled(cells(app).element(boundBy: 0))
        let photo = app.descendants(matching: .any)["places.viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "点一格打开详情")
        XCTAssertTrue(app.buttons["places.viewer.back"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)  // 放大成全图的动画
        return photo
    }

    @MainActor
    private func closeViewerWithBackButton(_ app: XCUIApplication) {
        tapWhenSettled(app.buttons["places.viewer.back"])
        waitUntilGone(app.descendants(matching: .any)["places.viewer"], "点返回键收回网格")
    }

    /// skyThreshold 是「这张图的天空在屏幕上」至少要数到的像素数（三倍图每隔 4 个像素抽一个；一张 76 点的缩略图里天空约有 1700 个）；
    /// skyNoise 是「没有」时允许数到的杂色。
    private static let skyThreshold = 300
    private static let skyNoise = 30

    /// SkyCount 是整屏里夹具图 101（夕阳，橙色天空）与 103（青绿色天空）的天空各数到多少像素；别的夹具图与地图底色都不在这两个颜色范围里。
    private typealias SkyCount = (orange: Int, teal: Int)

    /// countSky 截一张屏，数出两种天空的像素。
    @MainActor
    private func countSky() -> SkyCount {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return (-1, -1) }
        let width = image.width
        let height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return (-1, -1) }
        var count: SkyCount = (0, 0)
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let index = (y * width + x) * 4
                let red = Int(bytes[index])
                let green = Int(bytes[index + 1])
                let blue = Int(bytes[index + 2])
                if red >= 245, (130...215).contains(green), (60...140).contains(blue), red - blue >= 100 {
                    count.orange += 1
                } else if red <= 90, (105...170).contains(green), (110...175).contains(blue), green - red >= 40 {
                    count.teal += 1
                }
            }
        }
        return count
    }

    /// waitForSky 反复截屏数天空，直到满足条件，最多 10 秒；返回最后一次数到的结果，满不满足由调用方断言。
    @MainActor
    private func waitForSky(until reached: (SkyCount) -> Bool) -> SkyCount {
        var count = countSky()
        let deadline = Date().addingTimeInterval(10)
        while !reached(count), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.3)
            count = countSky()
        }
        return count
    }

    /// screenColor 取当前屏幕上某一点（单位是点）的颜色，三个分量 0 到 255。
    @MainActor
    private func screenColor(at point: CGPoint) -> (red: Int, green: Int, blue: Int) {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return (-1, -1, -1) }
        let scale = CGFloat(image.width) / XCUIApplication().frame.width
        let rect = CGRect(x: point.x * scale, y: point.y * scale, width: 1, height: 1)
        guard let pixel = image.cropping(to: rect) else { return (-1, -1, -1) }
        var bytes = [UInt8](repeating: 0, count: 4)
        let space = CGColorSpaceCreateDeviceRGB()
        guard
            let context = CGContext(
                data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return (-1, -1, -1) }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }
}
