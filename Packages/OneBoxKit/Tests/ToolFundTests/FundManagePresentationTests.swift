import Foundation
import Testing

@testable import ToolFund

/// 流水、待确认与已归档几处的文字，口径对着 Web 的 `FundCard.vue`、`TransactionsDialog.vue`、`FundView.vue`。
struct FundManagePresentationTests {
    @Test(
        "流水种类的中文；不认识的原样写",
        arguments: [
            ("buy", "买入"), ("dca", "定投"), ("sell", "卖出"), ("calibrate", "校准"), ("split", "split"), ("", ""),
        ])
    func kindLabel(kind: String, expected: String) {
        #expect(FundManagePresentation.kindLabel(kind) == expected)
    }

    @Test(
        "流水状态的中文；不认识的原样写",
        arguments: [("pending", "待确认"), ("confirmed", "已确认"), ("adjusted", "adjusted")])
    func statusLabel(status: String, expected: String) {
        #expect(FundManagePresentation.statusLabel(status) == expected)
    }

    @Test("详情页的持仓行：份额四位小数、成本两位，都有千分位")
    func holdingsLine() {
        let fund = sampleFund(shares: 6400.1234, cost: 18000)
        #expect(FundManagePresentation.holdingsLine(fund) == "份额 6,400.1234 · 成本 ¥18,000.00")
        #expect(FundManagePresentation.holdingsLine(sampleFund(shares: 0, cost: 0)) == "份额 0 · 成本 ¥0.00")
    }

    @Test("待确认的一行：日期、种类、金额；按份额卖出还没有金额就没有最后一段")
    func pendingLine() {
        let buy = PendingItem(id: 1, kind: "buy", tradeDate: "2026-12-08", amount: 100, shares: nil)
        #expect(FundManagePresentation.pendingLine(buy) == "2026-12-08 · 买入 · ¥100.00")
        let sell = PendingItem(id: 2, kind: "sell", tradeDate: "2026-12-08", amount: nil, shares: 12.5)
        #expect(FundManagePresentation.pendingLine(sell) == "2026-12-08 · 卖出")
        let other = PendingItem(id: 3, kind: "split", tradeDate: "2026-12-08", amount: 1234.5, shares: nil)
        #expect(FundManagePresentation.pendingLine(other) == "2026-12-08 · split · ¥1,234.50")
    }

    @Test("流水的第一行：日期、种类、状态")
    func transactionTitle() {
        let tx = sampleTransaction(kind: "dca", status: "pending", tradeDate: "2026-12-08")
        #expect(FundManagePresentation.transactionTitle(tx) == "2026-12-08 · 定投 · 待确认")
        let odd = sampleTransaction(kind: "split", status: "adjusted", tradeDate: "2026-12-07")
        #expect(FundManagePresentation.transactionTitle(odd) == "2026-12-07 · split · adjusted")
    }

    @Test("流水的第二行：有哪项写哪项，用「 · 」连起来；净值按原样写")
    func transactionDetail() {
        let full = sampleTransaction(amount: 100, shares: 66.6667, nav: 1.5)
        #expect(FundManagePresentation.transactionDetail(full) == "金额 100.00 · 份额 66.6667 · 净值 1.5")
        let precise = sampleTransaction(amount: 31.99, shares: 31.9959, nav: 3.1256)
        #expect(FundManagePresentation.transactionDetail(precise) == "金额 31.99 · 份额 31.9959 · 净值 3.1256")
        let pending = sampleTransaction(amount: 100, shares: nil, nav: nil)
        #expect(FundManagePresentation.transactionDetail(pending) == "金额 100.00")
        let sharesOnly = sampleTransaction(amount: nil, shares: 12.5, nav: nil)
        #expect(FundManagePresentation.transactionDetail(sharesOnly) == "份额 12.5")
        let bare = sampleTransaction(amount: nil, shares: nil, nav: nil)
        #expect(FundManagePresentation.transactionDetail(bare) == nil)
    }

    @Test("已归档基金的名字：空的就写代码，不裁空白（与 Web 的 `name || code` 一致）")
    func archivedName() {
        #expect(FundManagePresentation.archivedName(sampleArchived()) == "示例旧基金")
        let nameless = ArchivedFund(
            id: 10, code: "000010", name: "", archivedAt: "2026-06-02", realized: -12.5, totalReturn: -12.5)
        #expect(FundManagePresentation.archivedName(nameless) == "000010")
        let blank = ArchivedFund(
            id: 11, code: "000011", name: " ", archivedAt: "2026-06-02", realized: 0, totalReturn: 0)
        #expect(FundManagePresentation.archivedName(blank) == " ")
    }

    @Test("已归档基金名字下面的一行：代码与已实现收益，收益带号")
    func archivedLine() {
        #expect(FundManagePresentation.archivedLine(sampleArchived()) == "000009 · 已实现收益")
        #expect(FundManagePresentation.archivedRealized(sampleArchived()) == "+50.00")
        let loss = ArchivedFund(
            id: 10, code: "000010", name: "", archivedAt: "2026-06-02", realized: -12.5, totalReturn: -12.5)
        #expect(FundManagePresentation.archivedRealized(loss) == "-12.50")
    }

    @Test("已归档那一行读成一整句：片段之间只有一个空格")
    func archivedSummary() {
        #expect(FundManagePresentation.archivedSummary(sampleArchived()) == "000009 · 已实现收益 +50.00")
        let loss = ArchivedFund(
            id: 10, code: "000010", name: "", archivedAt: "2026-06-02", realized: -12.5, totalReturn: -12.5)
        #expect(FundManagePresentation.archivedSummary(loss) == "000010 · 已实现收益 -12.50")
    }

    @Test("记完交易的提示：待确认的多一句；方向用当时选的")
    func tradeRecorded() {
        #expect(
            FundManageMessages.tradeRecorded(sideTitle: "买入", date: "2026-12-09", pending: true)
                == "已记买入，交易日 2026-12-09，待净值公布后确认")
        #expect(
            FundManageMessages.tradeRecorded(sideTitle: "卖出", date: "2026-12-07", pending: false)
                == "已记卖出，交易日 2026-12-07")
    }

    @Test("校验文案的模板与 Web 一致")
    func templates() {
        #expect(FundManageMessages.pleaseFill("持有份额") == "请填写持有份额")
        #expect(FundManageMessages.malformed("持有份额") == "持有份额格式不正确")
        #expect(FundManageMessages.invalid("持有份额") == "持有份额无效")
    }

    @Test("iOS 独有的确认框文字")
    func confirmationTexts() {
        #expect(FundManageMessages.revokeMessage("2026-12-08 · 定投 · ¥100.00").hasPrefix("2026-12-08 · 定投 · ¥100.00\n"))
        #expect(FundManageMessages.removeTitle("示例旧基金") == "彻底删除示例旧基金？")
    }
}

extension FundManagePresentationTests {
    @Test("列表里整张卡片读成一句话：名字、代码与净值日、涨跌幅、三个数，开了定投或有待确认再各加一段")
    func cardSummary() {
        let pending = [PendingItem(id: 21, kind: "dca", tradeDate: "2026-12-08", amount: 100, shares: nil)]
        let full = sampleFund(
            name: "示例基金", navDate: "2026-12-07", changePct: 1.23, value: 20004.23, daily: 243.06,
            totalReturn: 2004.23, dcaAmount: 100, pending: pending)
        #expect(
            FundPresentation.cardSummary(full)
                == "示例基金，000001 · 2026-12-07，+1.23%，市值 20,004.23，日收益 +243.06，总收益 +2,004.23，定 100，待确认 1 笔")
        let bare = sampleFund(name: "", nav: nil, navDate: nil, changePct: nil, value: 0, daily: 0, totalReturn: 0)
        #expect(FundPresentation.cardSummary(bare) == "000001，000001 · —，市值 0.00，日收益 0.00，总收益 0.00")
    }
}
