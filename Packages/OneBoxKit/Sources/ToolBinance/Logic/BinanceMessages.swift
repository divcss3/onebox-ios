import Foundation

/// BinanceMessages 与 Web 设计文档第 5 节「固定文案」逐字一致（`scripts/ios-app-strings.test.mjs` 对着 Web 源码查）。
public enum BinanceMessages {
    // MARK: 导航与分段

    public static let addPair = "添加交易对"
    public static let totalBalance = "账户总余额"
    public static let tabsLabel = "持仓与委托"
    public static let tabPositions = "持有仓位"
    public static let tabOrders = "当前委托"
    public static let noPositions = "暂无持仓"
    public static let noOrders = "暂无委托"

    // MARK: 交易对卡片

    /// offsetChip 是「平仓偏移 ±{偏移}」；偏移由页面按 `price_decimals` 写入。
    public static func offsetChip(_ offset: String) -> String { "平仓偏移 ±\(offset)" }
    public static let orderLink = "下单"

    public static func editPairA11y(_ symbol: String) -> String { "编辑 \(symbol)" }
    public static func orderPairA11y(_ symbol: String) -> String { "下单 \(symbol)" }
    public static func movePairUpA11y(_ symbol: String) -> String { "上移 \(symbol)" }
    public static func movePairDownA11y(_ symbol: String) -> String { "下移 \(symbol)" }
    public static let sessionPreMarket = "盘前"
    public static let sessionRegular = "盘中"
    public static let sessionLunchBreak = "午休"
    public static let sessionClosingAuction = "收盘竞价"
    public static let sessionAfterMarket = "盘后"
    public static let sessionAfterClose = "已收盘"
    public static let sessionOvernight = "暗盘"
    public static let sessionNoTrading = "休市"

    public static func sessionLabel(_ type: String?) -> String {
        switch type {
        case "PRE_MARKET", "PRE_OPEN": sessionPreMarket
        case "REGULAR": sessionRegular
        case "LUNCH_BREAK": sessionLunchBreak
        case "CLOSING_AUCTION": sessionClosingAuction
        case "AFTER_MARKET": sessionAfterMarket
        case "AFTER_CLOSE": sessionAfterClose
        case "OVERNIGHT": sessionOvernight
        case "NO_TRADING": sessionNoTrading
        default: ""
        }
    }

    // MARK: 持仓

    public static let longBadge = "多"
    public static let shortBadge = "空"
    /// expandDetails 是读屏软件对持仓卡的操作：卡片本身点按展开，没有可见的按钮。iOS 独有：Web 用可聚焦的按钮与 aria-expanded。
    public static let expandDetails = "展开详情"
    /// collapseDetails 是读屏软件在持仓卡展开后的收起操作。iOS 独有：Web 用可聚焦的按钮与 aria-expanded。
    public static let collapseDetails = "收起详情"
    public static let closePosition = "一键平仓"
    public static let confirmClose = "确认平仓"
    public static let manualClose = "平仓"
    public static let quantityLabel = "持仓数量"
    public static let entryLabel = "开仓均价"
    public static let lastLabel = "最新价"
    public static let stopLossLabel = "止损价"
    public static let liquidationPrice = "强平价格"
    public static let fundingFeeLabel = "资金费"
    public static let fundingRateLabel = "资金费率"
    public static let nextFundingLabel = "下次资金费"
    public static let estimatedFundingLabel = "预估资金费"
    public static let floatingProfit = "浮盈"
    public static let floatingLoss = "浮亏"

    // MARK: 止损

    public static let lossAmountLabel = "亏损金额"
    public static let saveStopLoss = "保存止损价"
    public static let stopLossHint = "填亏损金额；到达止损价后按一键平仓偏移挂单，继续偏移 0.25 美元重挂，超过 2 美元市价平仓；留空清除。"
    public static let stopLossInvalid = "请输入有效的亏损金额（例如 100）"
    public static let stopLossMustBePositive = "亏损金额要大于 0，例如 100"
    public static let stopLossTooPrecise = "亏损金额最多 2 位小数"
    public static let stopLossTooLarge = "亏损金额过大，止损价不能低于 0"

    // MARK: 手动平仓表单

    public static let manualCloseAction = "挂单平仓"
    public static let confirmManualClose = "确认挂单平仓"

    // MARK: 委托

    public static let orderPrice = "委托价格"
    public static let orderPricePlaceholder = "留空按盘口价"
    public static let orderQty = "委托数量"
    public static let cancelOrder = "撤单"
    public static let editOrderPrice = "修改委托价格"
    public static let editOrderQty = "修改委托数量"
    public static let saveEdit = "保存修改"
    public static let orderModified = "已修改委托"

    // MARK: 改单校验

    public static let invalidNumber = "请输入有效的数字"
    public static let priceMustBePositive = "价格要大于 0"
    public static let qtyMustBePositive = "数量要大于 0"
    public static let qtyExceedsPosition = "委托数量不能超过当前持仓数量"
    public static func priceTooPrecise(_ decimals: Int) -> String { "价格最多 \(decimals) 位小数" }
    public static func qtyTooPrecise(_ decimals: Int) -> String { "数量最多 \(decimals) 位小数" }

    // MARK: 下单弹窗

    public static func perpetual(_ symbol: String) -> String { "\(symbol) 永续" }
    public static let buyLong = "买入做多 (Maker)"
    public static let sellShort = "卖出做空 (Maker)"

    // MARK: 编辑 / 添加交易对

    public static func editPairTitle(_ symbol: String) -> String { "编辑交易对 · \(symbol)" }
    public static let pairSymbol = "交易对名称"
    public static let defaultQty = "默认下单数量"
    public static let closeOffset = "一键平仓偏移价格"
    public static let targetSpread = "盈利进度目标百分比"
    public static let lots = "张"
    public static let usdt = "USDT"
    public static let percent = "%"
    public static let deletePair = "删除交易对"
    public static let confirmDelete = "确认删除"
    public static let savePair = "保存修改"
    public static let add = "添加"
    public static let cancel = "取消"

    // MARK: 交易对列表

    /// expandRemainingPairs 是交易对列表折叠时底部的展开文案；iOS 独有：Web 仍按分页展示，不分折叠。
    public static func expandRemainingPairs(_ count: Int) -> String { "展开其余 \(count) 个标的" }
    /// collapsePairs 是展开后的收起文案。iOS 独有：Web 不分折叠。
    public static let collapsePairs = "收起"

    // MARK: 成功提示

    public static let orderedLong = "已挂出买入做多委托"
    public static let orderedShort = "已挂出卖出做空委托"
    public static let closed = "已挂出平仓委托"
    public static let cancelled = "已撤销委托"
    public static let stopLossSaved = "已设置止损价"
    public static let stopLossCleared = "已清除止损价"
    public static let pairAdded = "已添加交易对"
    public static let pairSaved = "已保存"
    public static let pairDeleted = "已删除交易对"

    // MARK: 横幅（沿用）

    public static let retry = "重试"
    public static let problemTitle = "云服务现在不能下单"
    public static let linkTitle = "连不上云服务，或它的回应不对"
    public static let linkStale = "下面是最后一次读到的数据，暂时不能下单。"
    public static let failureTitleStale = "刷新失败"
    public static let failureTitleEmpty = "无法读取币安的状态"
    public static let failureStaleTail = "；下面是最后一次读到的数据，暂时不能下单"
    public static let failureRetrying = "，会继续自动重试"

    public static func failure(_ reason: String, hasData: Bool) -> String {
        reason + failureRetrying + (hasData ? failureStaleTail : "")
    }

    /// blockedReason 是写操作被停用时的说明。iOS 独有：Web 只停用按钮、不在卡片旁写这句。
    public static let blockedReason = "和云服务的连接出了问题，页面上的数据不是最新的，暂时不能下单；恢复后会自动可用。"
    /// staleQuote 是数据超时时的横幅说明。iOS 独有：Web 暂未单独写这条横幅文案。
    public static let staleQuote = "与币安的数据已经中断超过 10 秒，上面的价格不是最新的，暂时不能下单；恢复后会自动可用。"

    public static let uncertainTitle = "这次操作的结果不确定"
    public static let acknowledge = "知道了"
    public static let noAnswer =
        "页面没有收到明确的回应（网络中断、等得太久，或中间的网关出了错），这次操作可能已经执行。请先看页面上的持仓和挂单有没有变化，不要重复点击；确认没有变化再重试。"

    // MARK: K 线与订阅（沿用）

    public static let klineIntervalLabel = "K 线周期"
    public static let klineSummary = "K 线图，含 EMA(5)、EMA(15)、EMA(30) 三条均线"
    public static let klineLoading = "正在读取 K 线…"
    public static let klineEmpty = "云服务还没有这个周期的 K 线。"
    public static let klineReadFailed = "读取 K 线失败"
    public static let klineFailureLead = "K 线暂时读不到："
    public static let klineFailureTail = "；每隔几秒会自动重试。"
    /// klineAdjustHint 是读屏软件对图的操作提示。iOS 独有。
    public static let klineAdjustHint = "上下划动，往前或往后翻看"

    public static func klineFailure(_ reason: String) -> String {
        klineFailureLead + reason + klineFailureTail
    }

    public static func klineShowing(from: String, to: String) -> String { "图上是 \(from) 到 \(to)" }

    /// 十字线详情卡片的字段名，与 Web 的 `KlineChart.vue` 一致。
    public static let klineCardTime = "时间"
    public static let klineCardOpen = "开"
    public static let klineCardHigh = "高"
    public static let klineCardLow = "低"
    public static let klineCardClose = "收"
    public static let klineCardChange = "涨跌"
    public static let klineCardChangePercent = "涨跌幅"
    public static let klineCardAmplitude = "振幅"
    public static let klineCardVolume = "量"
    public static let klineCardQuoteVolume = "额"

    /// klineCrosshairPrice 是读屏软件读的水平十字线价格。iOS 独有：Web 的图不给读屏软件读这条线的价格。
    public static func klineCrosshairPrice(_ price: String) -> String { "水平线 \(price)" }

    public static let crossReadFailed = "读取订阅状态失败"
    public static let crossSaveFailed = "保存订阅失败"

    public static func crossLabel(_ name: String) -> String { "订阅金叉死叉（\(name)）" }

    public static let gaugeLabel = "盈利进度"
    public static let orderGaugeLabel = "委托进度"
}
