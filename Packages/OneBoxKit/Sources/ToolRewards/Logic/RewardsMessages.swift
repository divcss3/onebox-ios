import Foundation

/// RewardsMessages 是微软积分页上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `RewardsView.vue`、`ServiceCard.vue`、
/// `AccountRow.vue`、`TaskList.vue`、`tasks.ts`、`schedule.ts`、`status.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
public enum RewardsMessages {
    // MARK: 读取

    public static let loadFailureTitle = "无法加载 Rewards 的状态"
    public static let degradedNote = "部分数据暂时取不到，稍后会自动恢复。"
    public static let notInstalledTitle = "Rewards 服务还没有安装"
    public static let notInstalledNote =
        "这个页面管理的是服务器上的 Rewards 容器。先在服务器上运行 deploy/rewards/install.sh 安装并启动它，装好后刷新本页就能添加账号。步骤见 docs/rewards.md。"

    // MARK: 服务卡

    public static let headlineRestarting = "正在重启"
    public static let headlineDisconnected = "服务未连接"
    public static let headlineRunning = "正在运行任务"
    public static let headlineStarting = "任务启动中"
    public static let headlineStopping = "任务停止中"
    public static let headlineIdle = "空闲"
    public static let headlineUnknown = "状态未知"

    public static let stop = "停止"
    public static let apply = "应用变更"
    public static let runNow = "立即运行"
    public static let edit = "修改"

    public static let runStarted = "已开始运行"
    public static let stopRequested = "已发出停止指令"
    public static let applyRequested = "正在重启服务，几秒后账号变更生效"

    public static let pendingNote = "账号有变更还没生效。点「应用变更」会重启 Rewards 服务（几秒钟），重启后按新的账号运行。"
    public static let pendingBlocked = "任务运行结束后才能应用。"

    public static let releaseCurrent = "已是最新"
    public static let releasePending = "尚未检测更新"

    public static let scheduleTitle = "定时运行"
    public static let scheduleOff = "已关闭"
    public static let scheduleEveryAccount = "，每个账号各挑一个时刻"

    /// runStartedFor 是只运行某一个账号时的提示。
    public static func runStartedFor(_ email: String) -> String { "已开始运行 \(email)" }
    public static func detail(version: String) -> String { "Rewards \(version)" }
    public static func uptime(_ duration: String) -> String { "已运行 \(duration)" }
    public static func releaseUpdate(_ latest: String) -> String { "有新版本 v\(latest)" }
    public static func releaseLatest(_ latest: String) -> String { "最新 v\(latest)" }
    public static func releaseChecked(_ time: String) -> String { "检测于 \(time)" }
    public static func progressProcessing(_ account: String) -> String { "正在处理 \(account)" }
    public static func progressSeen(_ seen: Int, of total: Int) -> String { "已处理 \(seen)/\(total) 个账号" }
    public static func progressCollected(_ gain: String) -> String { "本轮已获得 \(gain) 分" }
    public static func scheduleWindow(_ window: String, next: String) -> String {
        "\(window)（北京时间）\(scheduleEveryAccount)\(next.isEmpty ? "" : "，今天最早 \(next) 开始")"
    }
    public static func scheduleLegacy(_ cron: String) -> String { "\(cron)（容器自带，固定时刻）" }
    public static func legacyActive(_ cron: String) -> String {
        "容器自带的定时（\(cron)）还开着，会按固定时刻另外再跑一次。点「修改」再保存一次，就会把它关掉。"
    }
    public static let legacyInactive = "想让它每天在一个时间段里随机开始，点「修改」选「开启」并保存，容器自带的固定时刻会被自动关掉。"
    public static func windowDescription(start: Int, end: Int) -> String { "每天 \(start)–\(end) 点之间随机" }
    public static func cronDescription(_ cron: String) -> String { "cron \(cron)" }
    public static func dailyAt(_ clock: String) -> String { "每天 \(clock)" }

    // MARK: 账号

    public static let accountsTitle = "账号"
    public static let noAccounts = "还没有账号，点「添加账号」加入第一个。"
    public static let balanceCaption = "当前积分"
    public static let missingPassword = "还没有保存密码，脚本无法登录这个账号。"
    public static let noRuns = "还没有运行记录。"
    public static let detailsTitle = "任务明细"
    public static let todayTasks = "今日任务"
    public static let lastRunTasks = "上次运行的任务"
    public static let quietErrorPrefix = "脚本的说明（英文）："

    public static func accountMeta(index: Int, geo: String, lang: String) -> String {
        "账号 \(index) · 地区 \(geo) · 语言 \(lang)"
    }
    public static let twoStep = "两步验证"
    public static func proxyMeta(_ label: String) -> String { "代理 \(label)" }
    public static func lastRun(_ time: String) -> String { "上次运行 \(time)" }
    public static func lastGain(_ gain: String) -> String { "获得 \(gain) 分" }
    public static func nextRun(_ clock: String) -> String { "计划今天 \(clock) 运行" }
    public static func lastError(_ text: String) -> String { "上次的错误：\(text)" }
    public static func partialNote(incomplete: Int) -> String {
        incomplete > 0
            ? "「部分完成」不是出错：脚本跑完了，只是有 \(incomplete) 项任务没做完或没能确认，具体见下面。"
            : "「部分完成」不是出错：脚本跑完了，只是有些任务没做完或没能确认。"
    }

    // MARK: 账号的操作

    public static let addAccount = "添加账号"
    public static let editAccount = "编辑账号"
    public static let runOne = "运行"
    public static let editOne = "编辑"
    public static let deleteOne = "删除"
    public static let confirmDelete = "确认删除"
    public static let cancel = "取消"
    public static let save = "保存"
    public static func runOneLabel(_ email: String) -> String { "只运行账号 \(email)" }
    public static func editOneLabel(_ email: String) -> String { "编辑账号 \(email)" }
    public static func deleteOneLabel(_ email: String) -> String { "删除账号 \(email)" }

    /// deleteTitle 与 `deleteMessage` 是确认删除的弹窗。
    /// iOS 独有：Web 把「删除」在原地换成「取消」「确认删除」两步，手机上改成弹窗，标题与说明是新写的。
    public static let deleteTitle = "删除这个账号？"
    public static func deleteMessage(_ email: String) -> String {
        "「\(email)」会从账号里去掉，脚本不再运行它。点「应用变更」后才会生效。"
    }

    public static let accountAdded = "已添加，点「应用变更」后生效"
    public static let accountSaved = "已保存，点「应用变更」后生效"
    public static let accountDeleted = "已删除，点「应用变更」后生效"

    // MARK: 账号表单

    public static let emailLabel = "邮箱"
    public static let emailRequired = "请填写邮箱"
    public static let passwordLabel = "密码"
    public static let passwordHint = "脚本登录微软账号时用。只保存在你自己的服务器上。"
    public static let totpLabel = "两步验证密钥（可选）"
    public static let totpHint = "账号开了验证器应用的两步验证才需要；填设置时显示的那串字母数字，不是 6 位验证码。"
    public static let recoveryLabel = "恢复邮箱（可选）"
    public static let recoveryHint = "微软要求核对恢复邮箱时，脚本用它来通过验证。"
    public static let reading = "正在读取…"
    public static func secretsFailure(_ reason: String) -> String {
        "无法读取已保存的密码、两步验证密钥和代理密码（\(reason)），这几项暂时不能修改；关掉表单再打开可以重试。"
    }

    public static let advancedTitle = "高级设置：地区、语言、代理"
    public static let advancedNote = "每个账号都会生成并长期保存自己的浏览器指纹，账号之间互不相同。想让出口地址也不同，就给账号配置独立的代理。"
    public static let geoLabel = "地区"
    public static let geoHint = "auto 表示按出口地址判断，也可以写两位国家代码，如 CN、US。"
    public static let langLabel = "语言"
    public static let langHint = "如 en、zh-CN。"
    public static let proxyUrlLabel = "代理地址"
    public static let proxyUrlPlaceholder = "http://127.0.0.1"
    public static let proxyUrlHint = "支持 http、https、socks4、socks5。留空表示不用代理，直接从服务器出去。"
    public static let proxyPortLabel = "代理端口"
    public static let portInvalid = "端口应当是 1 到 65535 的整数"
    public static let proxyUserLabel = "代理用户名（可选）"
    public static let proxyPasswordLabel = "代理密码（可选）"

    // MARK: 定时表单

    public static let modeOn = "开启"
    public static let modeOff = "关闭"
    public static let startHourLabel = "开始（时）"
    public static let endHourLabel = "结束（时）"
    public static let rangeInvalid = "结束时间要晚于开始时间"
    public static let scheduleNote =
        "北京时间。每个账号每天各自在这段时间里随机挑一个时刻，单独运行；同一时刻只能跑一个账号，撞上的会等前一个跑完。今天的时间段已经过了，就从明天开始。"
    /// editSchedule 是「修改」按钮的旁白：单读一个「修改」听不出改的是什么。
    /// iOS 独有：Web 的按钮只有「修改」两个字。
    public static let editSchedule = "修改定时运行"
    public static let saveSchedule = "保存计划"
    public static let scheduleSaved = "已保存计划"
    /// hourLabel 是下拉里的整点，写成「7 点」，不带分和秒。
    public static func hourLabel(_ hour: Int) -> String { "\(hour) 点" }

    // MARK: 运行记录、最近的错误与日志

    public static let historyTitle = "运行记录（最近 24 小时）"
    public static let noHistory = "最近 24 小时没有运行记录。到了定时的时间，或者点「立即运行」之后，这里会出现每一轮的结果。"
    public static let logsTitle = "日志"
    public static let logsIntro = "脚本的运行日志，排查登录失败、任务中断时看。"
    public static let openLogs = "查看最近的日志"
    public static let logsNote = "最近 200 条，最新的在最上面。"
    public static let refresh = "刷新"
    public static let logsLoadFailureTitle = "无法加载日志"
    public static let noLogs = "还没有日志。"

    public static func errorsTitle(_ count: Int) -> String { "最近的错误（\(count)）" }
    /// historySummary 是一轮运行的概况；没结束的一轮没有用时，就不写。
    public static func historySummary(gain: String, elapsed: String) -> String {
        "共获得 \(gain) 分" + (elapsed.isEmpty ? "" : " · 用时 \(elapsed)")
    }
    public static func historyAccountGain(_ gain: String) -> String { "\(gain) 分" }
    public static func incompleteNote(_ count: Int) -> String { "有 \(count) 项任务没做完或没能确认" }

    /// levelError 与 `levelWarn` 只用在旁白里：日志一行靠颜色分级别，看不见颜色的人要靠字知道这一行是错误还是警告。
    /// iOS 独有：Web 的日志只有颜色。
    public static let levelError = "错误"
    /// iOS 独有：见 `levelError`。
    public static let levelWarn = "警告"

    // MARK: 状态词

    public static let statusUnknown = "未知"
    /// statusLabels 是脚本的运行结果与账号结果的中文说法；认不出的原样显示（见 `RewardsStatus`）。
    public static let statusLabels: [String: String] = [
        "completed": "已完成",
        "partial": "部分完成",
        "skipped": "已跳过",
        "failed": "失败",
        "interrupted": "被中断",
        "cancelled": "已取消",
        "running": "进行中",
        "pending": "等待中",
    ]

    // MARK: 任务

    public static let noteIncomplete = "未完成"
    public static let noteCompleted = "已完成"
    public static let noteUnavailable = "账号没有"
    public static let noteNotApplicable = "脚本不处理"
    public static let punchCardsTitle = "打卡卡片"
    public static let punchCardUnnamed = "未命名的打卡卡片"
    public static let punchCardDone = "已完成"
    public static let punchCardActive = "进行中"

    public static func otherFold(count: Int) -> String { "另外 \(count) 项：账号没有或脚本不处理" }
    public static func punchProgress(done: Int, total: Int) -> String { "\(done) / \(total) 步" }
    public static func punchRemaining(_ points: String) -> String { "可拿 \(points) 分" }
    public static func punchLocked(_ steps: Int) -> String { "另有 \(steps) 步还没解锁" }
    public static func summaryIncomplete(_ count: Int) -> String { "未完成 \(count) 项" }
    public static func summaryCompleted(_ count: Int) -> String { "已完成 \(count) 项" }
    public static func summaryOther(_ count: Int) -> String { "其他 \(count) 项" }

    /// devices 是任务跑在哪种设备上的说法。
    public static let deviceDesktop = "电脑"
    public static let deviceMobile = "手机"

    // MARK: 任务的名字与缘由（键是脚本里的任务名与原因代码）

    /// activityNames 的键是脚本里的任务名。认不出的任务退回脚本自己的英文标签，别因为脚本新增一项就让这一行消失。
    public static let activityNames: [String: String] = [
        "daily-check-in": "每日签到",
        "daily-set": "每日任务集",
        "more-promotions": "更多活动",
        "punchcard-child": "打卡卡片的步骤",
        "punchcard-data": "打卡卡片的数据",
        "doClaimReward": "领取打卡奖励",
        "search": "电脑搜索",
        "desktop-search-quota": "电脑搜索额度",
        "mobile-search-quota": "手机搜索额度",
        "search-on-bing": "必应搜索任务",
        "read-to-earn": "阅读赚积分",
        "app-reward": "应用任务",
        "app-data": "应用数据",
        "url-reward": "网站奖励",
        "browser-earn": "赚积分页",
        "browser-search-api-report": "搜索上报",
        "visual-search": "视觉搜索",
        "edge-browsing": "Edge 浏览任务",
        "doClaimBonusPoints": "领取奖励积分",
        "doEnsureStreakProtection": "连续签到保护",
        "doActivateSearchPerk": "搜索加成",
    ]

    public static let alreadyDone = "之前就已经完成"
    public static let activationUnreadable = "没能开始活动：读不到所需的页面或数据"
    public static let searchReportFailed = "搜索没能成功上报"

    /// reasons 的键是脚本给的原因代码。同一个代码在不同任务里含义一致，所以只按原因翻译。
    public static let reasons: [String: String] = [
        "step-incomplete": "打卡卡片里的这一步还没做完，脚本也没能确认完成",
        "earn-pass-incomplete": "赚积分页没有跑完，只在这个页面里的任务没法确认",
        "earn-page-unavailable": "读不到赚积分页",
        "claimable-bonus-unknown": "没能确认有没有可以领取的奖励积分",
        "quota-incomplete": "今天的搜索次数还没搜满",
        "offer-not-complete": "活动还没做完",
        "offer-not-confirmed": "做了活动，但没能确认完成",
        "offer-verification-unavailable": "没能核实活动的完成情况",
        "offer-data-unavailable": "读不到活动的数据",
        "search-query-unavailable": "没有可用的搜索词",
        "query-source-unavailable": "搜索词的来源暂时取不到",
        "protection-not-confirmed": "没能确认连续签到保护已经开启",
        "no-protection-days": "没有剩余的保护天数",
        "claim-not-confirmed": "领取了，但没能确认到账",
        "claim-request-failed": "领取请求失败",
        "cookie-consent-blocked": "页面上的 Cookie 提示关不掉，挡住了按钮",
        "activation-control-missing": "找不到活动的开始按钮",
        "activation-not-confirmed": "点了开始，但没能确认已经生效",
        "activation-request-rejected": "微软拒绝了开始活动的请求",
        "activation-request-error": "开始活动的请求没有得到可核实的结果",
        "activation-data-unavailable": activationUnreadable,
        "activation-metadata-missing": activationUnreadable,
        "activation-page-unavailable": activationUnreadable,
        "activation-state-unavailable": activationUnreadable,
        "read-to-earn-no-progress": "读完文章，积分没有增加",
        "read-to-earn-progress-unchanged": "读完文章，积分没有增加",
        "search-report-failed": searchReportFailed,
        "search-report-not-acknowledged": searchReportFailed,
        "search-acquisition-failed": searchReportFailed,
        "server-incomplete": "微软那边显示还没完成",
        "server-not-acknowledged": "微软那边显示还没完成",
        "quest-children-unavailable": "读不到打卡卡片的步骤",
        "quest-list-unavailable": "读不到打卡卡片的步骤",
        "browser-page-unavailable": "浏览器页面打不开",
        "browser-unavailable": "浏览器页面打不开",
        "unknown-login-page": "登录页面和预期的不一样",
        "account-error": "运行时出了错",
        "activity-error": "运行时出了错",

        "already-complete": alreadyDone,
        "offer-already-complete": alreadyDone,
        "already-active": alreadyDone,
        "already-enabled": alreadyDone,

        "perk-unavailable": "没有可用的搜索加成",
        "offer-unavailable": "这个账号没有这项活动",
        "offer-not-present": "这个账号没有这项活动",
        "offer-locked": "活动还没解锁",
        "offer-disabled": "活动被微软关闭了",
        "offer-not-yet-available": "活动还没开放",

        "unsupported-promotion-type": "脚本还不支持这类活动",
        "mobile-not-applicable": "这项活动只能在电脑上做",
        "not-applicable": "这个账号不适用",
        "direct-claim-unavailable-in-browser-mode": "浏览器模式下没法直接领取",
    ]

    /// 额度读不到有两种完全不同的缘由，要分开说：手机搜索额度读不到多半是账号等级不够，其余才是读取失败。
    public static let quotaUnreadable = "读不到今天的搜索额度"
    public static let mobileQuotaLevel1 = "读不到手机搜索额度；1 级账号通常没有这一项"
    public static let mobileQuotaOther = "读不到手机搜索额度；账号等级不够时微软不提供"
}
