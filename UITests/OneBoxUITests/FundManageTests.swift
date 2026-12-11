import XCTest

/// 基金界面测试（交易与管理）：详情页、六个表单弹层、流水、归档与已归档。夹具回放，不连真实服务器；
/// 夹具是无状态的（写接口永远回同一份静态回答），所以这里验的是界面流程与提示，状态怎么变由包内的单元测试守着。
/// 与持仓页的测试一样，每次启动都用参数把排序与折叠盖回默认。
final class FundManageTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 详情页

    @MainActor
    func testOpeningACardShowsTheDetailPage() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)

        XCTAssertTrue(app.navigationBars["示例纳斯达克100指数A"].exists, "详情页以基金名为标题")
        XCTAssertEqual(item("fund.detail.1.name", in: app).label, "示例纳斯达克100指数A")
        XCTAssertEqual(item("fund.detail.holdings", in: app).label, "份额 6,400.1234 · 成本 ¥18,000.00")
        XCTAssertEqual(item("fund.detail.pending.21", in: app).label, "2026-12-08 · 定投 · ¥100.00")
        XCTAssertTrue(app.buttons["fund.detail.revoke.21"].exists, "待确认的每一笔都能撤销")
        for action in ["calibrate", "trade", "dca", "transactions", "rename", "archive"] {
            XCTAssertTrue(app.buttons["fund.detail.action.\(action)"].exists, "详情页要有「\(action)」")
        }
        XCTAssertEqual(app.buttons["fund.detail.action.trade"].label, "买入·卖出")
        attachScreenshot("fund-detail-light-standard")

        // 退回持仓页，汇总与卡片都还在。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("fund.card.1", in: app).exists)
    }

    @MainActor
    func testDetailOfAFundWithoutPendingHasNoPendingList() {
        let app = launch(.light, .standard)
        openDetail(of: 2, in: app)
        XCTAssertTrue(item("fund.detail.holdings", in: app).exists)
        XCTAssertFalse(item("fund.detail.pending.21", in: app).exists)
        XCTAssertFalse(app.staticTexts["待确认"].exists, "没有待确认的流水就没有这一块")
    }

    @MainActor
    func testDetailDark() {
        let app = launch(.dark, .standard)
        openDetail(of: 1, in: app)
        attachScreenshot("fund-detail-dark-standard")
    }

    /// 详情页的操作是分组里整行可点的行（图标、文字、整行热区），不是两列的小按钮。
    @MainActor
    func testDetailActionsAreFullWidthRows() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        for action in ["calibrate", "trade", "dca", "transactions", "rename", "archive"] {
            let row = app.buttons["fund.detail.action.\(action)"]
            XCTAssertGreaterThanOrEqual(row.frame.width, app.frame.width - 40, "「\(action)」是整行")
            XCTAssertGreaterThanOrEqual(row.frame.height, 44, "「\(action)」的热区高不小于 44 pt")
        }
    }

    @MainActor
    func testDetailAccessibilityXL() {
        let app = launch(.light, .xl)
        openDetail(of: 1, in: app)
        XCTAssertTrue(app.buttons["fund.detail.action.archive"].exists, "大字号下六个按钮仍然都在")
        attachScreenshot("fund-detail-light-xl")
        app.swipeUp()
        attachScreenshot("fund-detail-light-xl-scrolled")
    }

    // MARK: 添加基金

    @MainActor
    func testAddFundChecksTheFormBeforeSending() {
        let app = launch(.light, .standard)
        openAdd(in: app)
        tapWhenSettled(app.buttons["fund.add.submit"])

        let error = item("fund.add.code.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "基金代码为 6 位数字")
        XCTAssertFalse(item("toast.success", in: app).exists, "校验没过不能说成功")
        XCTAssertTrue(item("fund.add", in: app).exists, "校验没过弹层不关")
        attachScreenshot("fund-add-error-light-standard")

        type("000001", into: app.textFields["fund.add.code"])
        type("10", into: app.textFields["fund.add.holding"])
        tapWhenSettled(app.buttons["fund.add.submit"])
        let pair = item("fund.add.holding.error", in: app)
        XCTAssertTrue(pair.waitForExistence(timeout: 5))
        XCTAssertEqual(pair.label, "份额为空或 0 时，持有收益必须为 0 或留空", "互相矛盾的错误记在持有收益上")
        XCTAssertFalse(item("fund.add.code.error", in: app).exists, "改对了的那一项错误随之消失")
    }

    @MainActor
    func testAddFundSucceedsWithAToast() {
        let app = launch(.light, .standard)
        openAdd(in: app)
        type("000001", into: app.textFields["fund.add.code"])
        type("100", into: app.textFields["fund.add.shares"])
        type("-5.5", into: app.textFields["fund.add.holding"])
        attachScreenshot("fund-add-filled-light-standard")
        tapWhenSettled(app.buttons["fund.add.submit"])

        XCTAssertTrue(waitForToast("success", containing: "已添加基金", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("fund.add", in: app)), "保存成功弹层就关上")
        attachScreenshot("fund-add-toast-light-standard")
    }

    @MainActor
    func testAddFundFailureStaysInTheSheet() {
        let app = launch(.light, .standard, scenario: "write-error")
        openAdd(in: app)
        type("000001", into: app.textFields["fund.add.code"])
        tapWhenSettled(app.buttons["fund.add.submit"])

        let failure = item("fund.add.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["基金服务暂时无法保存"].exists, "写服务器的原话，写在弹层里")
        XCTAssertTrue(item("fund.add", in: app).exists, "失败了弹层不关")
        XCTAssertEqual(app.textFields["fund.add.code"].value as? String, "000001", "敲的字留着")
        XCTAssertFalse(item("toast.error", in: app).exists, "弹层会挡住提示，失败写在弹层里，不弹提示")
        attachScreenshot("fund-add-failure-light-standard")
    }

    @MainActor
    func testAddFundDark() {
        let app = launch(.dark, .standard)
        openAdd(in: app)
        attachScreenshot("fund-add-dark-standard")
    }

    @MainActor
    func testAddFundAccessibilityXL() {
        let app = launch(.light, .xl)
        openAdd(in: app)
        attachScreenshot("fund-add-light-xl")
        tapWhenSettled(app.buttons["fund.add.submit"])
        XCTAssertTrue(item("fund.add.code.error", in: app).waitForExistence(timeout: 5))
        attachScreenshot("fund-add-error-light-xl")
    }

    @MainActor
    func testCancellingTheAddSheetClosesItWithoutSaving() {
        let app = launch(.light, .standard)
        openAdd(in: app)
        tapWhenSettled(app.buttons["fund.add.cancel"])
        XCTAssertTrue(waitForDisappearance(of: item("fund.add", in: app)))
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    // MARK: 弹层的停靠高度

    /// 输入框少的弹层先停在半屏、可以拉到全屏；表单长的（买入·卖出、添加基金）直接全屏。
    @MainActor
    func testShortFormsStopAtHalfHeightAndLongOnesAtFull() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.rename"])
        let rename = item("fund.rename", in: app)
        XCTAssertTrue(rename.waitForExistence(timeout: 10))
        XCTAssertLessThan(rename.frame.height, app.frame.height * 0.75, "改名只有一个输入框，先停在半屏")
        attachScreenshot("fund-rename-detent-light-standard")
        tapWhenSettled(app.buttons["fund.rename.cancel"])
        XCTAssertTrue(waitForDisappearance(of: item("fund.rename", in: app)))

        tapWhenSettled(app.buttons["fund.detail.action.trade"])
        let trade = item("fund.trade", in: app)
        XCTAssertTrue(trade.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(trade.frame.height, app.frame.height * 0.85, "买入·卖出的表单长，直接全屏")
    }

    // MARK: 校准、定投、改名

    @MainActor
    func testCalibrateStartsWithTheCurrentValuesAndSaves() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.calibrate"])

        let shares = app.textFields["fund.calibrate.shares"]
        XCTAssertTrue(shares.waitForExistence(timeout: 10))
        XCTAssertEqual(shares.value as? String, "6400.1234", "输入框一开始是现在的份额")
        XCTAssertEqual(app.textFields["fund.calibrate.holding"].value as? String, "2004.23")
        attachScreenshot("fund-calibrate-light-standard")

        replaceText(of: shares, with: "")
        tapWhenSettled(app.buttons["fund.calibrate.submit"])
        XCTAssertEqual(item("fund.calibrate.shares.error", in: app).label, "请填写持有份额")

        replaceText(of: shares, with: "6500")
        tapWhenSettled(app.buttons["fund.calibrate.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已校准持仓", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("fund.calibrate", in: app)))
    }

    @MainActor
    func testDcaZeroTurnsItOff() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.dca"])

        let amount = app.textFields["fund.dca.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        XCTAssertEqual(amount.value as? String, "100", "输入框一开始是现在的定投金额")
        replaceText(of: amount, with: "1.234")
        tapWhenSettled(app.buttons["fund.dca.submit"])
        XCTAssertEqual(item("fund.dca.amount.error", in: app).label, "定投金额最多两位小数")

        replaceText(of: amount, with: "0")
        tapWhenSettled(app.buttons["fund.dca.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已关闭定投", in: app))
    }

    @MainActor
    func testRenameSaves() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.rename"])

        let name = app.textFields["fund.rename.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "示例纳斯达克100指数A")
        replaceText(of: name, with: "")
        tapWhenSettled(app.buttons["fund.rename.submit"])
        XCTAssertEqual(item("fund.rename.name.error", in: app).label, "名称长度为 1–60 个字符")

        type("我的基金", into: name)
        tapWhenSettled(app.buttons["fund.rename.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已改名", in: app))
    }

    // MARK: 买入与卖出

    @MainActor
    func testBuyRecordsAPendingTrade() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.trade"])

        let amount = app.textFields["fund.trade.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["fund.trade.shares"].exists, "买入不填份额")
        attachScreenshot("fund-trade-buy-light-standard")

        tapWhenSettled(app.buttons["fund.trade.submit"])
        XCTAssertEqual(item("fund.trade.amount.error", in: app).label, "请填写买入金额")

        type("100", into: amount)
        tapWhenSettled(app.buttons["fund.trade.submit"])
        XCTAssertTrue(
            waitForToast("success", containing: "已记买入，交易日 2026-12-08，待净值公布后确认", in: app),
            "夹具回的是一笔待确认的买入")
        XCTAssertTrue(waitForDisappearance(of: item("fund.trade", in: app)))
    }

    @MainActor
    func testSellAllNeedsNoSharesAndRecordsAConfirmedTrade() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.trade"])
        XCTAssertTrue(app.textFields["fund.trade.amount"].waitForExistence(timeout: 10))

        app.segmentedControls["fund.trade.side"].buttons["卖出"].tap()
        let shares = app.textFields["fund.trade.shares"]
        XCTAssertTrue(shares.waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["fund.trade.amount"].exists, "卖出不填金额")
        XCTAssertTrue(shares.isEnabled)

        tapWhenSettled(app.switches["fund.trade.all"])
        XCTAssertEqual(app.switches["fund.trade.all"].value as? String, "1")
        XCTAssertFalse(shares.isEnabled, "全部卖出时份额框用不着，灰掉")
        attachScreenshot("fund-trade-sell-all-light-standard")

        tapWhenSettled(app.buttons["fund.trade.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已记卖出，交易日 2026-12-07", in: app))
    }

    @MainActor
    func testFutureDateIsRefused() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.trade"])
        let amount = app.textFields["fund.trade.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        type("100", into: amount)
        type("2026-12-09", into: app.textFields["fund.trade.date"])
        tapWhenSettled(app.buttons["fund.trade.submit"])

        let error = item("fund.trade.date.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "不能记到将来", "「今天」以服务器给的为准（夹具里是 2026-12-08）")
        XCTAssertFalse(item("toast.success", in: app).exists)
        attachScreenshot("fund-trade-date-error-light-standard")
    }

    // MARK: 流水

    @MainActor
    func testTransactionsListsEveryKindAndRevokesBySwipe() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])

        let pending = item("fund.tx.21", in: app)
        XCTAssertTrue(pending.waitForExistence(timeout: 10))
        XCTAssertTrue(pending.label.contains("2026-12-08 · 定投 · 待确认"))
        XCTAssertTrue(pending.label.contains("金额 100.00"))
        XCTAssertTrue(item("fund.tx.18", in: app).label.contains("份额 31.9959 · 净值 3.1256"))
        XCTAssertTrue(item("fund.tx.12", in: app).label.contains("卖出"))
        XCTAssertTrue(item("fund.tx.1", in: app).label.contains("校准"))
        attachScreenshot("fund-transactions-light-standard")

        pending.swipeLeft()
        let revoke = app.buttons["fund.tx.revoke.21"]
        XCTAssertTrue(revoke.waitForExistence(timeout: 5), "左划应当露出「撤销」")
        attachScreenshot("fund-transactions-swipe-light-standard")
        revoke.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "撤销前要有确认")
        XCTAssertTrue(pending.exists, "还没确认，行不能先消失")
        XCTAssertTrue(alert.staticTexts["撤销这笔流水？"].exists)
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "2026-12-08 · 定投 · 待确认")).firstMatch
                .exists)
        attachScreenshot("fund-transactions-confirm-light-standard")
        alert.buttons["确认撤销"].tap()

        XCTAssertTrue(waitForToast("success", containing: "已撤销", in: app))
    }

    @MainActor
    func testCancellingTheRevokeKeepsTheRow() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])
        let row = item("fund.tx.21", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        app.buttons["fund.tx.revoke.21"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["取消"].tap()
        XCTAssertFalse(item("toast.success", in: app).waitForExistence(timeout: 2), "取消了就不该撤、不该有成功提示")
        XCTAssertTrue(row.exists)
    }

    @MainActor
    func testTransactionsDark() {
        let app = launch(.dark, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])
        XCTAssertTrue(item("fund.tx.21", in: app).waitForExistence(timeout: 10))
        attachScreenshot("fund-transactions-dark-standard")
    }

    @MainActor
    func testTransactionsAccessibilityXL() {
        let app = launch(.light, .xl)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])
        XCTAssertTrue(item("fund.tx.21", in: app).waitForExistence(timeout: 10))
        attachScreenshot("fund-transactions-light-xl")
    }

    @MainActor
    func testNoTransactionsSaysSo() {
        let app = launch(.light, .standard, scenario: "tx-empty")
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])
        XCTAssertTrue(app.staticTexts["还没有流水。"].waitForExistence(timeout: 10))
        attachScreenshot("fund-transactions-empty-light-standard")
    }

    @MainActor
    func testTransactionsLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "tx-error")
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.transactions"])
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["基金服务暂时读不出流水"].exists, "写服务器的原话")
        XCTAssertTrue(app.buttons["重试"].exists)
        attachScreenshot("fund-transactions-error-light-standard")

        app.buttons["重试"].tap()
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 10), "夹具一直是失败的：重试后仍是失败提示")
    }

    // MARK: 撤销与归档

    @MainActor
    func testRevokingAPendingTradeFromTheDetailPageAsksFirst() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.revoke.21"])

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["撤销这笔流水？"].exists)
        XCTAssertTrue(item("fund.detail.pending.21", in: app).exists, "还没确认，那一笔不能先消失")
        alert.buttons["确认撤销"].tap()
        XCTAssertTrue(waitForToast("success", containing: "已撤销", in: app))
    }

    @MainActor
    func testArchiveExplainsTheConsequencesThenLeavesTheDetailPage() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.archive"])

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["归档基金"].exists)
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "按最新净值结清持仓")).firstMatch.exists,
            "要写明归档会做什么")
        XCTAssertTrue(
            alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "此操作不可在对话框里撤销")).firstMatch.exists)
        attachScreenshot("fund-archive-confirm-light-standard")
        alert.buttons["确认归档"].tap()

        XCTAssertTrue(waitForToast("success", containing: "已归档", in: app))
        XCTAssertTrue(item("fund.summary.value", in: app).waitForExistence(timeout: 10), "归档之后退回持仓页")
        XCTAssertFalse(app.navigationBars["示例纳斯达克100指数A"].exists)
    }

    @MainActor
    func testCancellingTheArchiveChangesNothing() {
        let app = launch(.light, .standard)
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.archive"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["取消"].tap()
        XCTAssertFalse(item("toast.success", in: app).waitForExistence(timeout: 2))
        XCTAssertTrue(app.navigationBars["示例纳斯达克100指数A"].exists, "取消了还停在详情页")
    }

    @MainActor
    func testFailedArchiveShowsAToastAndStaysOnThePage() {
        let app = launch(.light, .standard, scenario: "write-error")
        openDetail(of: 1, in: app)
        tapWhenSettled(app.buttons["fund.detail.action.archive"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["确认归档"].tap()

        XCTAssertTrue(waitForToast("error", containing: "基金服务暂时无法保存", in: app), "页面上的操作失败弹提示")
        XCTAssertTrue(app.navigationBars["示例纳斯达克100指数A"].exists, "没归档成功，不退回")
        XCTAssertTrue(app.buttons["fund.detail.action.archive"].isEnabled, "失败后按钮恢复可用")
        attachScreenshot("fund-archive-failure-light-standard")
    }

    // MARK: 已归档

    @MainActor
    func testArchivedSectionIsClosedUntilOpened() {
        let app = launch(.light, .standard, scenario: "with-archived")
        let toggle = item("fund.archived.toggle", in: app)
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠", "已归档默认收起")
        XCTAssertFalse(item("fund.archived.9", in: app).exists)

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let row = item("fund.archived.9", in: app)
        reveal(row, in: app)
        XCTAssertEqual(item("fund.archived.9.name", in: app).label, "示例旧基金")
        XCTAssertEqual(item("fund.archived.9.line", in: app).label, "000009 · 已实现收益 +50.00")
        XCTAssertEqual(item("fund.archived.10.name", in: app).label, "000010", "名字是空串时写代码")
        XCTAssertEqual(item("fund.archived.10.line", in: app).label, "000010 · 已实现收益 -12.50")
        app.swipeUp()
        attachScreenshot("fund-archived-light-standard")
    }

    @MainActor
    func testRestoreShowsAToast() {
        let app = launch(.light, .standard, scenario: "with-archived")
        openArchived(in: app)
        tapWhenSettled(app.buttons["fund.archived.restore.9"])
        XCTAssertTrue(waitForToast("success", containing: "已恢复", in: app))
    }

    @MainActor
    func testRemoveAsksForAConfirmationWithTheWarning() {
        let app = launch(.light, .standard, scenario: "with-archived")
        openArchived(in: app)
        tapWhenSettled(app.buttons["fund.archived.remove.9"])

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["彻底删除示例旧基金？"].exists, "要写明删的是哪一只")
        XCTAssertTrue(
            alert.staticTexts["将连历史与快照一起删除，累计收益曲线会永久改变，且无法恢复。"].exists, "要写明后果")
        XCTAssertTrue(item("fund.archived.9", in: app).exists, "还没确认，那一项不能先消失")
        attachScreenshot("fund-remove-confirm-light-standard")
        alert.buttons["确认删除"].tap()
        XCTAssertTrue(waitForToast("success", containing: "已彻底删除", in: app))
    }

    @MainActor
    func testCancellingTheRemoveChangesNothing() {
        let app = launch(.light, .standard, scenario: "with-archived")
        openArchived(in: app)
        tapWhenSettled(app.buttons["fund.archived.remove.9"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["取消"].tap()
        XCTAssertFalse(item("toast.success", in: app).waitForExistence(timeout: 2))
        XCTAssertTrue(item("fund.archived.9", in: app).exists)
    }

    @MainActor
    func testFailedRestoreShowsAToast() {
        let app = launch(.light, .standard, scenario: "write-error")
        openArchived(in: app)
        tapWhenSettled(app.buttons["fund.archived.restore.9"])
        XCTAssertTrue(waitForToast("error", containing: "基金服务暂时无法保存", in: app))
        XCTAssertTrue(app.buttons["fund.archived.restore.9"].isEnabled, "失败后按钮恢复可用")
    }

    @MainActor
    func testArchivedDark() {
        let app = launch(.dark, .standard, scenario: "with-archived")
        openArchived(in: app)
        app.swipeUp()
        attachScreenshot("fund-archived-dark-standard")
    }

    @MainActor
    func testArchivedAccessibilityXL() {
        let app = launch(.light, .xl, scenario: "with-archived")
        openArchived(in: app)
        app.swipeUp()
        attachScreenshot("fund-archived-light-xl")
    }

    // MARK: 帮手

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool(
            "fund", appearance, size, scenario: scenario,
            arguments: ["-fund.sort", "", "-fund.holdings.open", ""])
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openDetail 点进某只基金的详情页，并等到它的标题出现。
    @MainActor
    private func openDetail(of id: Int, in app: XCUIApplication) {
        let card = item("fund.card.\(id)", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(card)
        XCTAssertTrue(item("fund.detail.holdings", in: app).waitForExistence(timeout: 10), "要进到详情页")
    }

    @MainActor
    private func openAdd(in app: XCUIApplication) {
        let add = app.buttons["fund.add.open"]
        XCTAssertTrue(add.waitForExistence(timeout: 12))
        tapWhenSettled(add)
        XCTAssertTrue(item("fund.add", in: app).waitForExistence(timeout: 10))
    }

    /// openArchived 滚到页面底部、展开「已归档」。
    @MainActor
    private func openArchived(in app: XCUIApplication) {
        let toggle = item("fund.archived.toggle", in: app)
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        reveal(item("fund.archived.9", in: app), in: app)
    }

    /// reveal 往上推页面，直到元素点得到。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 8) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable { app.swipeUp() }
    }

    /// type 点进输入框、敲字；表单里的框一开始是空的（或者是要整个换掉的，见 `replaceText`）。
    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        tapWhenSettled(field)
        field.typeText(text)
    }

    /// replaceText 点进输入框，删光原来的字，再敲新的（空串就只删）。
    /// 第一下点在哪光标就落在哪，所以聚焦后再点一次输入框的最右边，把光标送到文字末尾。
    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        tapWhenSettled(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5))
        if !text.isEmpty { field.typeText(text) }
    }
}
