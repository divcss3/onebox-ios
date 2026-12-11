import Foundation

/// BinanceMessages 是币安页上固定的中文，与 Web 的 `BinanceView.vue`、`MarketCard.vue`、`SideCard.vue`、`EntryPanel.vue`、
/// `PositionDetails.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。含数字的句子是 `static func` 模板，不在守卫范围内，
/// 措辞同样照抄 Web；iOS 独有的几条在注释里标明。
public enum BinanceMessages {
    // MARK: 横幅

    public static let retry = "重试"
    /// problemTitle 是云服务自己说「现在不能下单」时的标题，原因是它回的 `problem.message`。
    public static let problemTitle = "云服务现在不能下单"
    public static let linkTitle = "连不上云服务，或它的回应不对"
    public static let linkStale = "下面是最后一次读到的数据，暂时不能下单。"
    public static let failureTitleStale = "刷新失败"
    public static let failureTitleEmpty = "无法读取币安的状态"
    /// failureStaleTail 接在失败原因后面：手里有旧数据时多说一句它不能用来下单。
    public static let failureStaleTail = "；下面是最后一次读到的数据，暂时不能下单"
    /// failureRetrying 接在失败原因后面：读取会自动重试。
    public static let failureRetrying = "，会继续自动重试"

    /// failure 是 OneBox 自己的接口读失败时的说明：原因，再说会自动重试；手里有旧数据时多一句。
    public static func failure(_ reason: String, hasData: Bool) -> String {
        reason + failureRetrying + (hasData ? failureStaleTail : "")
    }

    /// blockedReason 是连接出了问题时所有操作的停用原因：页面上的数据不是最新的，不能凭它下单。
    public static let blockedReason = "和云服务的连接出了问题，页面上的数据不是最新的，暂时不能下单；恢复后会自动可用。"
    /// outdated 是云服务还是单向持仓的老版本时的说明：云服务和 OneBox 分开部署，先后到达之间会有这样一段时间。
    public static let outdated =
        "云服务的版本比页面旧：它回的状态里没有多头和空头两个方向。请等云服务部署完（GitHub Actions 里的 deploy-cloud 任务）再刷新；这期间不能下单。"

    // MARK: 行情卡

    public static let crossMargin = "全仓"
    public static let isolatedMargin = "逐仓"
    public static let contractKind = "永续合约 · 双向持仓 ·"
    public static let noQuote = "还没有行情：云服务还没从币安读到数据。"
    public static let staleQuote = "与币安的数据已经中断超过 10 秒，上面的价格不是最新的，暂时不能下单；恢复后会自动可用。"

    /// contract 是标题右侧的一行：「永续合约 · 双向持仓 · 全仓 5 倍」。
    public static func contract(margin: String, leverage: Int) -> String {
        "\(contractKind) \(margin) \(leverage) 倍"
    }

    /// account 是账户余额一行。
    public static func account(wallet: String, available: String) -> String {
        "账户余额 \(wallet) 美元，可用 \(available) 美元"
    }

    // MARK: K 线图

    public static let klineTitle = "K 线图"
    public static let klineIntervalLabel = "K 线周期"
    public static let klineSummary = "K 线图，含 EMA(5)、EMA(15)、EMA(30) 三条均线"
    public static let klineLoading = "正在读取 K 线…"
    public static let klineEmpty = "云服务还没有这个周期的 K 线。"
    /// klineReadFailed 是读 K 线失败、又没有服务器的话可说时的兜底（比如页面自己出了错）。
    public static let klineReadFailed = "读取 K 线失败"
    /// klineFailureLead 与 klineFailureTail 夹着失败原因：读取会自动重试，所以只是说一声。
    public static let klineFailureLead = "K 线暂时读不到："
    public static let klineFailureTail = "；每隔几秒会自动重试。"
    /// klineLatest 是图往回翻之后的「回到最新」按钮。iOS 独有：Web 的图靠手把图拖回右边，手机上图只占半屏、拖回去要拖很远，所以多这一个按钮。
    public static let klineLatest = "回到最新"
    /// klineAdjustHint 是读屏软件对图的操作提示。iOS 独有：Web 的图靠键盘或鼠标拖动，读屏用户在手机上上下划动来前后翻。
    public static let klineAdjustHint = "上下划动，往前或往后翻看"

    public static func klineFailure(_ reason: String) -> String {
        klineFailureLead + reason + klineFailureTail
    }

    /// klineShowing 是读屏软件读到的图此刻画的是哪一段：往回翻之后读数仍是最新一根，没有这一句就听不出翻到了哪里。
    public static func klineShowing(from: String, to: String) -> String { "图上是 \(from) 到 \(to)" }

    // MARK: 金叉死叉订阅

    public static let crossExplain =
        "EMA(5) 上穿 EMA(30) 是金叉，下穿是死叉；出现时推送到手机（Bark）。只能订阅一个周期，订阅这个会取消别的。"
    public static let crossReadFailed = "读取订阅状态失败"
    public static let crossSaveFailed = "保存订阅失败"
    /// crossElsewhereLead 与 crossElsewhereTail 夹着现在订阅的那个周期的名字：订阅的不是图此刻看的这个周期时，说明开关改的是什么。
    public static let crossElsewhereLead = "现在订阅的是 "
    public static let crossElsewhereTail = "，打开上面的开关会改订这个周期。"

    /// crossLabel 是开关旁的字，写明开关是替图此刻看的这个周期订的。
    public static func crossLabel(_ name: String) -> String { "订阅金叉死叉（\(name)）" }

    public static func crossElsewhere(_ name: String) -> String {
        crossElsewhereLead + name + crossElsewhereTail
    }

    // MARK: 方向卡

    public static let gaugeLabel = "盈亏进度"
    public static let detailsTitle = "详情与加仓"
    public static let pendingSuffix = "挂单中"
    public static let openSuffix = "开仓"
    public static let positionSuffix = "持仓"
    public static let entryPrice = "持仓均价"
    public static let markPrice = "当前价"
    public static let quantity = "数量"
    public static let liquidation = "强平价"
    public static let lots = "张"
    public static let unmanagedNote = "这个持仓不是 OneBox 开的，云服务不会替它挂止盈单。"
    public static let verifying = "币安没有明确回应这张单，云服务正在向它核实结果；核实清楚之前不能下新单。"
    public static let queueNote =
        "挂单只在盘口排队等成交，成交之后云服务会立刻挂上止盈单；撤销只影响这张没成交的单，另一个方向不受影响。"
    public static let eventsTitle = "最近的事件"

    /// positionTitle 是有持仓时的卡片标题；pendingTitle 是只有挂单、还没成交时的；openTitle 是什么都没有时的。
    public static func positionTitle(_ name: String) -> String { name + positionSuffix }
    public static func pendingTitle(_ name: String) -> String { name + pendingSuffix }
    public static func openTitle(_ name: String) -> String { name + openSuffix }
    /// addPendingTitle 是持仓上还挂着加仓单时，详情里的小标题。
    public static func addPendingTitle(_ name: String) -> String { name + "加仓挂单中" }
    /// unmanagedTitle 是不是 OneBox 开的持仓上不能下单时，详情里的小标题。
    public static func unmanagedTitle(_ name: String) -> String { "不能在这个" + name + "持仓上下单" }

    /// entryLine 是挂单的一句话：「做多 1 张，挂在 600.00，已成交 0.3 / 1，已挂 12 秒。」
    public static func entryLine(label: String, qty: String, price: String, filled: String, ageSec: Int) -> String {
        "\(label) \(qty) 张，挂在 \(price)，已成交 \(filled) / \(qty)，已挂 \(ageSec) 秒。"
    }

    /// entryNote 是持仓卡片折叠时仍要露出的一句：排着队的加仓单不能从眼前消失。
    public static func entryNote(filled: String, qty: String) -> String {
        "加仓单还没成交完：已成交 \(filled) / \(qty)，展开「\(detailsTitle)」可以查看和撤销。"
    }

    /// addTitle 是持仓上可以加仓时，详情里的小标题。
    public static func addTitle(_ name: String) -> String { name + "加仓" }

    /// stepDown 是滑块左侧「减一格」按钮的读屏说法。iOS 独有：Web 的滑块靠键盘方向键一格一格地动，手机上没有，所以多这两个按钮。
    public static let stepDown = "减一格"
    /// stepUp 是滑块右侧「加一格」按钮的读屏说法。iOS 独有，原因同 `stepDown`。
    public static let stepUp = "加一格"

    // MARK: 下单表单

    public static let profitTitle = "盈多少美元就平仓"
    public static let orderNoQuote = "还没有行情，暂时不能下单。"
    public static let cancelEntry = "撤销挂单"

    /// quantityReadout 是数量一行右侧的说明里数字后面的部分：「 张，最多 3（1 张 = 1 QQQ）」；数字本身单独加粗。
    public static func quantityReadout(max: String) -> String { " 张，最多 \(max)（1 张 = 1 QQQ）" }

    /// profitUnit 是止盈金额一行右侧的说明里数字后面的部分。
    public static let profitUnit = " 美元"
    /// profitKeptLead 是加仓时滑块没动过的说明里数字前面的部分：沿用持仓现在的止盈目标，不往云服务送新的。
    public static let profitKeptLead = "沿用 "
    /// profitKeptSpeech 是同一件事给读屏软件说的话。
    public static func profitKeptSpeech(_ amount: String) -> String { "沿用当前的止盈目标 \(amount) 美元" }

    /// startOpen 与 startAdd 是第一步按钮的字；confirmOpen、confirmAdd 与 confirmAddTarget 是第二步（确认）按钮的字：
    /// 把要下的单写全，免得拿旧的「是」去确认新的内容。
    public static func startOpen(_ label: String) -> String { label + "挂单" }
    public static func startAdd(_ name: String) -> String { name + "加仓挂单" }
    public static func confirmOpen(label: String, qty: String, amount: String) -> String {
        "确认\(label) \(qty) 张，盈 \(amount) 美元平仓"
    }
    public static func confirmAdd(name: String, qty: String) -> String { "确认\(name)加仓 \(qty) 张" }
    public static func confirmAddTarget(name: String, qty: String, amount: String) -> String {
        "确认\(name)加仓 \(qty) 张，改为盈 \(amount) 美元平仓"
    }

    // MARK: 止盈价

    public static let tpTitle = "调整止盈价"
    public static let tpApply = "改止盈价"
    public static let tpOutdated = "云服务的版本比页面旧，暂时不能调整止盈价；等云服务部署完再刷新。"
    public static let tpNoQuote = "还没有行情，暂时不能调整止盈价。"
    public static let tpNoRange =
        "现在没有可选的止盈价：止盈价要在开仓均价盈利的一侧，又只能离现价 0.2 到 10 美元，这个持仓的亏损已经超出了这个范围。"

    /// tpApplyTo 是拖过滑块之后按钮上的字：「改止盈价为 618.80」。
    public static func tpApplyTo(_ price: String) -> String { "改止盈价为 \(price)" }
    /// tpCurrent 是没拖过滑块时的读数：止盈单现在挂的价格；还没有价格写破折号。
    public static func tpCurrent(_ price: String) -> String { "当前 \(price)" }
    /// tpGap 是拖过之后读数后面的括号：现价到选中价格的距离，多头的止盈价在现价之上，空头在现价之下。
    public static func tpGap(side: BinanceSide, distance: String) -> String {
        (side == .long ? "高于" : "低于") + "现价 " + distance
    }

    // MARK: 止盈单的状态

    /// protectNone 是云服务不管理的持仓：没有止盈单。
    public static let protectNone = "没有"
    public static let protectMissing = "还没挂上，会自动补挂"
    public static let protectFailed = "挂单失败，会自动重试"

    /// protectMissingAt 是还没挂上、但已经定好价格的止盈单。
    public static func protectMissingAt(_ price: String) -> String { "还没挂上，会自动补挂（\(price)）" }
    /// protectFailedWith 是挂单失败并带着币安给的原因。
    public static func protectFailedWith(_ reason: String) -> String { "挂单失败：\(reason)，会自动重试" }

    // MARK: 操作的结果

    /// opened、added、cancelled 与 tpChanged 是操作成功后的提示。
    public static func opened(_ name: String) -> String { "已挂出\(name)开仓单" }
    public static func added(_ name: String) -> String { "已挂出\(name)加仓单" }
    public static func cancelled(_ name: String) -> String { "已撤销\(name)挂单" }
    public static func tpChanged(name: String, price: String) -> String { "已把\(name)的止盈价改为 \(price)" }

    public static let uncertainTitle = "这次操作的结果不确定"
    public static let acknowledge = "知道了"
    /// noAnswer 是没有收到明确回应时说的话：网络中断、等得太久或中间的网关出了错，请求可能已经到了云服务。
    public static let noAnswer =
        "页面没有收到明确的回应（网络中断、等得太久，或中间的网关出了错），这次操作可能已经执行。请先看页面上的持仓和挂单有没有变化，不要重复点击；确认没有变化再重试。"
}
