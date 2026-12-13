import Foundation

/// RewardsMessages 是微软积分页上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `RewardsView.vue`、`ServiceCard.vue`、
/// `AccountRow.vue`、`schedule.ts`、`status.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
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
            ? "「部分完成」不是出错：脚本跑完了，只是有 \(incomplete) 项任务没做完或没能确认。"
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

    // MARK: 最近的错误与日志

    public static let logsTitle = "日志"
    public static let logsIntro = "脚本的运行日志，排查登录失败、任务中断时看。"
    public static let openLogs = "查看最近的日志"
    public static let logsNote = "最近 200 条，最新的在最上面。"
    public static let refresh = "刷新"
    public static let logsLoadFailureTitle = "无法加载日志"
    public static let noLogs = "还没有日志。"

    public static func errorsTitle(_ count: Int) -> String { "最近的错误（\(count)）" }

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
}
