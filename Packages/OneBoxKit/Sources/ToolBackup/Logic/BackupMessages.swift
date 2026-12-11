import Foundation

/// BackupMessages 是异地备份页面上固定的中文，除标了「iOS 独有」的几条，都与 Web 的 `BackupView.vue`、`StatusCard.vue`、
/// `SetupCard.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
public enum BackupMessages {
    // MARK: 提示

    public static let connected = "已连接 Google Drive"
    public static let disconnected = "已断开 Google Drive"
    public static let started = "已开始备份"
    public static let codeCopied = "已复制授权码"
    public static let loadFailureTitle = "无法加载备份的状态"

    // MARK: 状态卡

    public static let headlineRunning = "正在备份…"
    public static let headlineAuthInvalid = "Google 授权已失效"
    public static let headlineNotReady = "还没配置完"
    public static let headlineLastFailed = "上次备份失败"
    public static let headlineLastPartial = "上次备份部分成功"
    public static let headlineHealthy = "运行正常"
    public static let headlineReady = "已就绪"
    public static let runNow = "立即备份"
    public static let disconnect = "断开连接"

    /// disconnectTitle 与 disconnectMessage 是断开确认框的两句：iOS 独有（Web 是行内两步确认，没有这段说明）。
    public static let disconnectTitle = "断开 Google Drive？"
    /// disconnectMessage 写明后果：iOS 独有。
    public static let disconnectMessage = "断开后备份会停止，要重新连接 Google Drive 才能继续。网盘里已有的备份不受影响。"

    // MARK: 配置步骤

    public static let setupTitle = "完成这几步，备份就会自动开始"
    public static let clientTitle = "填写 Google 客户端"
    public static let clientDone = "已填写。"
    /// clientMissing 在 Web 里后面跟一个「去系统管理」按钮；iOS 的工具之间不互相跳转，所以只写在哪里配。
    public static let clientMissing = "到「系统管理」的「异地备份」里填写客户端 ID 和客户端密钥。怎么在 Google 申请，见 docs/backup.md。"
    public static let passphraseTitle = "设置备份口令"
    public static let passphraseDone = "已设置。请另外保存一份，丢了口令，网盘里的备份就解不开。"
    public static let passphraseShort = "口令太短，至少要 12 位。到「系统管理」改一下。"
    public static let passphraseMissing = "备份文件用口令加密，网盘上的文件没有它打不开。到「系统管理」设置一个至少 12 位的口令。"
    public static let authorizationTitle = "连接 Google Drive"
    public static let authorizationDone = "已连接。"
    public static let authorizationInvalid =
        "Google 已经不认之前的授权了：可能在 Google 账号里撤销过，或者应用还处在「测试」状态（令牌 7 天就过期）。重新连接就好，见 docs/backup.md。"
    public static let authorizationNeedsClient = "先完成第一步。"
    public static let authorizationIntro = "备份要放进你自己的 Google Drive。点下面的按钮，在你自己的浏览器里完成授权，服务器不会看到你的 Google 密码。"
    public static let connect = "连接 Google Drive"
    public static let reconnect = "重新连接 Google Drive"
    public static let stepDone = "已完成"
    public static let stepTodo = "未完成"

    // MARK: 设备码

    public static let pendingIntro = "在任意设备的浏览器里打开下面的网址，输入这个授权码，再同意授权："
    public static let openVerification = "打开授权页面"
    public static let copyCode = "复制授权码"

    // MARK: 历史与说明

    public static let historyTitle = "备份记录"
    public static let historyEmpty = "还没有备份记录。配置完成后会马上备份一次，之后按设定的间隔自动备份。"
    public static let aboutTitle = "备份了什么"
    public static let aboutLines = [
        "数据库：一致的快照，压缩后加密，每次备份一份，只保留最近几份。",
        "「文件」工具里上传的全部文件：每个文件单独加密，没有变化的不会重传；网盘上的备份只增不删，你在「文件」里删掉的文件不会从网盘消失。",
        "不包含 config.yaml 和 Rewards 的账号文件，这两样请自己另外保管。",
        "全部放在你的 Google Drive 的「OneBox Backup」文件夹里。OneBox 只能看到自己创建的文件，看不到你网盘里的其他东西。",
        "恢复要用备份口令解密，方法见 docs/backup.md。",
    ]

    // MARK: 带参数的写法

    /// detailLine 是状态卡上的第二行：「每 12 小时备份一次 · 数据库保留最近 28 份 · 下次备份 2026-12-08 20:00」。
    /// 备份正在进行或还没排下次时，不写「下次备份」。
    public static func detailLine(intervalHours: Int, keepCount: Int, nextRun: String?) -> String {
        var parts = ["每 \(intervalHours) 小时备份一次", "数据库保留最近 \(keepCount) 份"]
        if let nextRun { parts.append("下次备份 \(nextRun)") }
        return parts.joined(separator: " · ")
    }

    public static func lastGood(_ time: String) -> String { "上次成功备份 \(time)" }

    public static func expiresNote(_ time: String) -> String { "授权码在 \(time) 前有效，授权完成后这里会自动更新。" }

    public static func triggerLabel(_ trigger: String) -> String { trigger == "manual" ? "手动" : "定时" }
}
