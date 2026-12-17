import UIKit
import XCTest

/// 「地点」页的界面测试：全是模拟数据，不连任何服务器；地图是系统自带的 Apple 地图。
/// 断言守的是入口与底部导航栏的收放、地图上的气泡与四个悬浮按钮（右上角的收藏与「查看全部」，右下角的定位与搜索）、
/// 照片列表与年份按钮、详情页的手势与几个状态；
/// 样子由截图交给人看（`node scripts/ios.mjs screenshots`）。
final class PlacesTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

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

        backButton(app).tap()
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

    // MARK: 地图

    @MainActor
    func testMapShowsFavoritesOnTopRightAndLocateAboveSearch() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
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
        XCTAssertEqual(favorites.midY, backButton(app).frame.midY, accuracy: 6, "「我的收藏」与返回键在同一行")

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
    func testFavoritesButtonOpensTheFavoritesList() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        tapWhenSettled(app.buttons["places.favorites"])
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点右上角的爱心进入收藏列表")
        XCTAssertTrue(app.navigationBars["我的收藏"].exists, "标题是「我的收藏」")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 10), "默认就有收藏")
        XCTAssertFalse(app.buttons["places.favoritesFilter"].exists, "列表页的右上角不再有收藏开关")
        XCTAssertTrue(app.buttons["places.year.all"].exists, "默认收藏跨好几年，顶部有年份按钮")
        attachScreenshot("places-favorites-light-standard")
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
    func testSearchExpandsFiltersAndClears() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        let before = bubbles(app).count

        tapWhenSettled(app.buttons["places.search"])
        let field = app.textFields["places.search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "点搜索按钮展开成输入框")
        XCTAssertFalse(app.buttons["places.search"].exists, "展开后圆钮变成了输入框")
        attachScreenshot("places-search-open-light-standard")

        field.typeText("香港")
        dismissKeyboardTip(app)
        let hongKong = app.descendants(matching: .any).matching(
            NSPredicate(
                format:
                    "identifier BEGINSWITH 'places.bubble.' AND (label CONTAINS '香港' OR label CONTAINS '油尖旺' OR label CONTAINS '中西区' OR label CONTAINS '维多利亚' OR label CONTAINS '太平山')"
            ))
        XCTAssertTrue(hongKong.firstMatch.waitForExistence(timeout: 10), "按城市搜，留下的是香港的气泡")
        waitUntilGone(
            app.descendants(matching: .any).matching(
                NSPredicate(format: "identifier BEGINSWITH 'places.bubble.' AND label CONTAINS '光明区'")
            ).firstMatch,
            "不匹配的气泡随着输入立刻消失")
        Thread.sleep(forTimeInterval: 1.4)
        let navigationBottom = app.navigationBars.firstMatch.frame.maxY
        for bubble in bubbles(app).allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(
                bubble.frame.minY, navigationBottom - 2, "镜头摆好后，命中的气泡整个露在导航栏下面：\(bubble.frame)")
        }
        attachScreenshot("places-search-hongkong-light-standard")

        XCTAssertTrue(app.buttons["places.search.clear"].exists, "有内容时输入框里有清除键")
        app.buttons["places.search.clear"].tap()
        XCTAssertEqual((field.value as? String).flatMap { $0 == PlacesTests.placeholder ? "" : $0 }, "", "一键清空")
        XCTAssertTrue(waitForBubbles(app))
        XCTAssertGreaterThanOrEqual(bubbles(app).count, min(before, 2), "清空后气泡回来了")

        field.tap()
        field.typeText("zzzz")
        dismissKeyboardTip(app)
        XCTAssertTrue(app.descendants(matching: .any)["places.noResult"].waitForExistence(timeout: 5), "什么也搜不到时给一句提示")
        attachScreenshot("places-search-empty-light-standard")

        app.buttons["places.search.close"].tap()
        XCTAssertTrue(app.buttons["places.search"].waitForExistence(timeout: 5), "收起后又是右下角的一个圆钮")
        XCTAssertFalse(field.exists)
        XCTAssertFalse(app.descendants(matching: .any)["places.noResult"].exists, "收起搜索同时清掉筛选")
    }

    @MainActor
    func testSearchingFavoritesKeepsOnlyTheFavorites() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        tapWhenSettled(app.buttons["places.search"])
        app.textFields["places.search.field"].typeText("收藏")
        dismissKeyboardTip(app)
        Thread.sleep(forTimeInterval: 2.5)
        XCTAssertTrue(waitForBubbles(app), "有收藏的地方还有气泡")
        attachScreenshot("places-search-favorites-light-standard")
    }

    // MARK: 查看全部

    @MainActor
    func testViewAllMergesIntoTheFavoritesButtonAndOpensEveryResult() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        let favorites = app.buttons["places.favorites"]
        let heartBefore = favorites.frame
        XCTAssertFalse(app.buttons["places.viewAll"].exists, "没搜索时右上角只有爱心")

        search(app, "东京")
        let viewAll = app.buttons["places.viewAll"]
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "搜到东西后右上角多出「查看全部」")
        XCTAssertTrue(viewAll.label.hasPrefix("查看全部"), "读作「查看全部」加数量：\(viewAll.label)")
        Thread.sleep(forTimeInterval: 1.0)  // 合体的过渡
        let merged = viewAll.frame
        XCTAssertEqual(merged.midY, favorites.frame.midY, accuracy: 3, "和爱心在同一行")
        let gap = favorites.frame.minX - merged.maxX
        XCTAssertTrue((-1...16).contains(gap), "紧挨着爱心、合成一组：间隔 \(gap)")
        XCTAssertEqual(favorites.frame.maxX, heartBefore.maxX, accuracy: 2, "爱心留在原位，「查看全部」是从它左边长出来的")
        attachScreenshot("places-viewall-light-standard")

        tapWhenSettled(viewAll)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点「查看全部」进入照片列表")
        XCTAssertTrue(app.navigationBars["东京"].exists, "标题是搜索词")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 10))
        let ids = cells(app).allElementsBoundByIndex.map(\.identifier)
        XCTAssertGreaterThanOrEqual(ids.count, 9)
        XCTAssertTrue(
            ids.allSatisfy { $0.hasPrefix("places.cell.senso-ji-") || $0.hasPrefix("places.cell.shibuya-") },
            "列表里是东京的两处，不是别的：\(ids)")
        XCTAssertEqual(yearButtons(app).count, 0, "东京的照片都在一年里，不显示年份按钮")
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
    func testViewAllOfAMultiYearSearchOffersYearButtons() {
        let app = launch(.light, .standard)
        XCTAssertTrue(waitForBubbles(app))
        search(app, "香港")
        tapWhenSettled(app.buttons["places.viewAll"])
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["香港"].exists)
        XCTAssertTrue(app.buttons["places.year.all"].waitForExistence(timeout: 5), "香港去了两次、跨两个年份：有年份按钮")
        XCTAssertEqual(yearButtons(app).count, 3, "「全部」加两个年份")
        XCTAssertTrue(app.buttons["places.year.\(thisYear - 1)"].exists)
        XCTAssertTrue(app.buttons["places.year.\(thisYear - 2)"].exists)
        attachScreenshot("places-viewall-years-light-standard")
    }

    @MainActor
    func testViewAllDarkAndLargestText() {
        let dark = launch(.dark, .standard)
        XCTAssertTrue(waitForBubbles(dark))
        search(dark, "香港")
        XCTAssertTrue(dark.buttons["places.viewAll"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.4)
        attachScreenshot("places-viewall-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        XCTAssertTrue(waitForBubbles(large))
        search(large, "香港")
        let viewAll = large.buttons["places.viewAll"]
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10))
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
        let bubble = openGrid(app)
        XCTAssertNotNil(bubble)
        XCTAssertTrue(app.navigationBars["光明区"].exists, "标题只有地点名")
        waitUntilTabBarGone(app, "网格页也不显示底部导航栏")

        let cells = cells(app)
        XCTAssertGreaterThanOrEqual(cells.count, 9, "网格里一屏有很多格")
        let first = cells.element(boundBy: 0).frame
        let second = cells.element(boundBy: 1).frame
        XCTAssertEqual(first.width, first.height, accuracy: 1, "每一格是正方形")
        XCTAssertEqual(second.minX - first.maxX, 2, accuracy: 1.5, "格子之间是紧凑等距的 2 pt")
        let videos = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'places.cell.' AND label BEGINSWITH '视频，'"))
        XCTAssertGreaterThan(videos.count, 0, "视频的格子读作「视频，时长，时间」")
        XCTAssertTrue(
            videos.firstMatch.label.range(of: #"^视频，\d+:\d{2}，"#, options: .regularExpression) != nil, "时长写成 0:15 这样")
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
        _ = openGrid(dark)
        attachScreenshot("places-grid-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        _ = openGrid(large)
        attachScreenshot("places-grid-light-xl")
    }

    @MainActor
    func testBubbleGridOffersYearButtonsAndFiltersByYear() {
        let app = launch(.light, .standard)
        _ = openGrid(app)
        let all = app.buttons["places.year.all"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "光明区的照片跨好几年，顶部有年份按钮")
        XCTAssertTrue(all.isSelected, "默认看全部")
        let current = app.buttons["places.year.\(thisYear)"]
        let last = app.buttons["places.year.\(thisYear - 1)"]
        XCTAssertTrue(current.exists && last.exists, "今年与去年的按钮都在")
        XCTAssertLessThan(all.frame.minX, current.frame.minX, "「全部」在最前")
        XCTAssertLessThan(current.frame.minX, last.frame.minX, "年份由新到旧")
        XCTAssertGreaterThanOrEqual(all.frame.minY, app.navigationBars.firstMatch.frame.maxY - 2, "年份按钮在导航栏下面")
        XCTAssertGreaterThanOrEqual(all.frame.height, 44, "按钮再小，点按范围也不小于 44 pt")
        XCTAssertTrue(cells(app).element(boundBy: 0).label.contains("今天 15:58"), "全部：最新的一张在最前")
        attachScreenshot("places-grid-years-light-standard")

        tapWhenSettled(last)
        waitUntil(last, "isSelected == true", "点哪个年份，哪个就亮起来")
        XCTAssertFalse(all.isSelected)
        waitUntil(cells(app).element(boundBy: 0), "label CONTAINS '\(thisYear - 1)年'", "列表只剩去年拍的")
        let labels = cells(app).allElementsBoundByIndex.map(\.label)
        XCTAssertFalse(labels.isEmpty)
        XCTAssertTrue(labels.allSatisfy { $0.contains("\(thisYear - 1)年") }, "格子都是去年的：\(labels)")
        attachScreenshot("places-grid-year-light-standard")

        tapWhenSettled(all)
        waitUntil(cells(app).element(boundBy: 0), "label CONTAINS '今天 15:58'", "回到全部，最新的又在最前")
        XCTAssertTrue(all.isSelected)
    }

    // MARK: 详情页

    @MainActor
    func testViewerShowsTheTitleCapsuleScrubberAndOnlyTheHeartAction() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)

        let title = app.buttons["places.viewer.title"]
        XCTAssertTrue(title.exists)
        XCTAssertTrue(title.label.contains("凤凰英荟城 (光明区)"), "胶囊里是地点名：\(title.label)")
        XCTAssertTrue(title.label.contains("今天 15:58"), "和拍摄时间：\(title.label)")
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
        _ = openGrid(app)
        let firstID = cells(app).element(boundBy: 0).identifier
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
    func testTitleTapOpensTheExifCardAndTappingOutsideClosesIt() {
        let app = launch(.light, .standard)
        _ = openViewer(app)
        tapWhenSettled(app.buttons["places.viewer.title"])

        let card = app.descendants(matching: .any)["places.exif"]
        XCTAssertTrue(card.waitForExistence(timeout: 5), "点胶囊标题弹出 EXIF 卡片")
        XCTAssertEqual(app.staticTexts["places.exif.camera"].label, "Apple iPhone 16 Pro Max")
        XCTAssertEqual(app.staticTexts["places.exif.format"].label, "HEIF")
        XCTAssertEqual(app.staticTexts["places.exif.lens"].label, "超广角相机 — 13 mm ƒ2.2")
        XCTAssertEqual(app.staticTexts["places.exif.style"].label, "标准")
        XCTAssertEqual(app.staticTexts["places.exif.resolution"].label, "12 MP · 3024 × 4032 · 808 KB")
        let parameters = app.descendants(matching: .any)["places.exif.parameters"].label
        for part in ["ISO 4000", "25 mm", "0.6 ev", "ƒ2.2", "3.5 s"] {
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
    func testSwipingUpOpensTheExifCardAndDraggingItDownClosesIt() {
        let app = launch(.light, .standard)
        let photo = openViewer(app)
        photo.swipeUp()
        let card = app.descendants(matching: .any)["places.exif"]
        XCTAssertTrue(card.waitForExistence(timeout: 5), "在大图上往上滑弹出 EXIF 卡片")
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
        XCTAssertTrue(dark.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-exif-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        _ = openViewer(large)
        tapWhenSettled(large.buttons["places.viewer.title"])
        XCTAssertTrue(large.descendants(matching: .any)["places.exif"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-exif-light-xl")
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
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("places-viewer-scrubber-light-standard")

        let scrubber = app.descendants(matching: .any)["places.viewer.scrubber"]
        let afterTap = title.label
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: scrubber.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)))
        waitUntil(title, "label != '\(afterTap)'", "拖动缩略图条，大图跟着换")
    }

    @MainActor
    func testVideoShowsACoverWithAPlayControl() {
        let app = launch(.light, .standard)
        _ = openGrid(app)
        let video = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'places.cell.' AND label BEGINSWITH '视频，'")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(video, in: app, x: 0.5))
        tapWhenSettled(video)
        let play = app.buttons["places.viewer.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "视频的封面上有播放键")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("places-viewer-video-light-standard")
        play.tap()
        waitUntil(play, "label == '暂停'", "点播放后变成暂停")
    }

    // MARK: 辅助

    private static let placeholder = "搜索地点、城市或内容"

    /// launch 以夹具模式把「地点」推入「更多」里打开（`-OneBoxOpenTool`）。
    @MainActor
    private func launch(_ appearance: FixtureAppearance, _ size: FixtureTextSize) -> XCUIApplication {
        launchTool("places", appearance, size)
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

    /// yearButtons 是列表页顶部的年份按钮（含「全部」）；只有一个年份时一个也没有。
    @MainActor
    private func yearButtons(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'places.year.'"))
    }

    /// thisYear 是今年：模拟数据里的年份结构相对它排，测试也按它算。
    private var thisYear: Int { Calendar.current.component(.year, from: Date()) }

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

    /// openGrid 点开光明区那个最大的气泡，进入它的网格。
    @MainActor
    @discardableResult
    private func openGrid(_ app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(waitForBubbles(app), "要先有气泡")
        let bubble = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'places.bubble.' AND label CONTAINS '光明区'")
        ).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 10), "默认镜头里有光明区的气泡")
        tapWhenSettled(bubble)
        XCTAssertTrue(app.descendants(matching: .any)["places.grid"].waitForExistence(timeout: 10), "点气泡进入网格")
        XCTAssertTrue(cells(app).firstMatch.waitForExistence(timeout: 10))
        return bubble
    }

    /// openViewer 点开网格里的第一格（光明区里最新的一张：今天 15:58 的照片）并返回大图。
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
