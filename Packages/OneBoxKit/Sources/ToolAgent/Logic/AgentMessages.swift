import Foundation

/// AgentMessages 是 Agent 页上固定的中文，与 Web 的 `AgentView.vue`、`ThreadList.vue`、`ChatHeader.vue`、`RenameDialog.vue`、
/// `UsageSummary.vue` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。含变量的句子是 `static func` 模板，不在守卫范围内，
/// 措辞同样照抄 Web；iOS 独有的几条在注释里标明。
public enum AgentMessages {
    // MARK: Codex 服务的状态

    public static let notConnectedHeading = "没连上 Codex 服务"
    public static let notConnectedText =
        "服务器上的 onebox-codex 没有在运行，或者连不上。在服务器上执行 systemctl status onebox-codex 看看原因，修好之后点「重新检查」。"
    public static let notInstalledHeading = "服务器上还没装 Codex 服务"
    public static let notInstalledText =
        "在服务器上运行 deploy/agent/install.sh 安装并启动 onebox-codex，装好之后点「重新检查」；步骤见 docs/agent.md。"
    public static let recheck = "重新检查"

    // MARK: 新会话

    public static let newThread = "新会话"
    public static let intro =
        "直接用中文说想做什么，Codex 会在这台服务器上查看、排查；打开输入框下面的「允许修改文件」后，也可以让它修改。"
    public static let introSandbox =
        "它以服务器上的 onebox 用户运行，命令不会逐条问你。默认只读：不能写文件，命令里也不能联网；打开「允许修改文件」后，之后发的消息才放开全部权限。"
    public static let providerLabel = "模型服务商"
    public static let providerHint = "一个会话从头到尾用同一家，开始后不能换。"
    public static let openRouter = "OpenRouter"
    public static let deepSeek = "DeepSeek"

    /// workdir 接在沙箱说明后面，说明 Codex 工作的目录。
    public static func workdir(_ path: String) -> String { "工作目录：\(path)。" }

    // MARK: 会话列表

    public static let threadsTitle = "会话"
    public static let loading = "正在加载…"
    public static let retry = "重试"
    public static let noThreads = "还没有会话。发出第一句话，它就会出现在这里。"
    public static let olderThreads = "更早的会话"
    public static let running = "运行中"
    public static let untitledThread = "未命名会话"

    /// currentThread 是读屏软件读到正在看的那个会话时补的一句。iOS 独有：Web 靠 `aria-current`。
    public static let currentThread = "当前会话"

    // MARK: 改名与删除

    public static let rename = "重命名"
    public static let renameTitle = "重命名会话"
    public static let renameLabel = "会话名称"
    public static let cancel = "取消"

    /// close 是会话列表弹层左上角的按钮。iOS 独有：Web 的会话列表是页面里的一栏，不是弹层。
    public static let close = "关闭"
    public static let save = "保存"
    public static let delete = "删除"
    public static let renamed = "已重命名"
    public static let deleted = "已删除"

    /// deleteMessage 是删除确认弹窗里的说明。iOS 独有：Web 的删除是同一个按钮点两次确认，系统弹窗要有一句话说明后果。
    public static let deleteMessage = "删除后无法恢复。"

    /// deleteTitle 是删除确认弹窗的标题。iOS 独有：理由同 `deleteMessage`。
    public static func deleteTitle(_ name: String) -> String { "删除「\(name)」？" }

    // MARK: 用量

    public static let noUsage = "本会话 暂无用量记录"
    public static let balanceShort = "（不足）"
    public static let quotaUsedUp = "（已用完）"

    public static func usageTokens(_ tokens: String) -> String { "本会话 \(tokens) Token" }
    public static func usageHit(_ rate: String) -> String { "缓存命中 \(rate)" }
    public static func usageCost(_ cost: String) -> String { "预估 \(cost)" }
    public static func balance(_ amount: String) -> String { "余额 \(amount)" }
    public static func quota(remaining: Int, limit: Int) -> String { "今日剩余次数 \(remaining) / \(limit)" }

    // MARK: 对话内容

    public static let attachment = "[附件]"
    public static let contextCompacted = "已整理对话上下文"

    /// unknownItem 是一种没见过的条目：只写出它的类型，免得内容悄悄消失。
    public static func unknownItem(_ type: String) -> String { "（\(type)）" }

    // MARK: 对话区

    public static let working = "Agent 正在工作…"
    public static let stopped = "已停止"
    public static let turnFailed = "这一轮没有完成"
    public static let olderMessages = "更早的消息"
    public static let emptyThread = "这个会话里还没有消息。"
    public static let reconnecting = "实时连接断了，正在重连…"
    public static let newThreadInstead = "写个新会话"
    public static let replying = "Agent 正在回复"
    public static let replyDone = "Agent 回复结束"

    /// copy 是长按一条消息或一段输出时菜单里的「复制」。iOS 独有：Web 里直接选中文字复制。
    public static let copy = "复制"

    /// copied 是复制成功后弹的提示。iOS 独有：Web 里直接选中文字复制，浏览器不说什么。
    public static let copied = "已复制"

    /// scrollToBottom 是往上翻着读、新内容又在来时，对话右下角的按钮。iOS 独有：Web 用键盘的 End 键或拖滚动条。
    public static let scrollToBottom = "回到底部"

    // MARK: 条目

    public static let reasoningTitle = "思考过程"
    public static let thinking = "思考中…"
    public static let commandFallbackTitle = "命令"
    public static let commandRegion = "命令"
    public static let outputRegion = "命令输出"
    public static let output = "输出"
    public static let outputCut = "（太长，只留了最后一部分）"
    public static let noOutputYet = "还没有输出"
    public static let noOutput = "没有输出"
    public static let noFilesYet = "还没有具体的文件"
    public static let plan = "计划"
    public static let underASecond = "不到 1 秒"
    public static let stepInProgress = "进行中"
    public static let stepCompleted = "已完成"
    public static let stepFailed = "失败"
    public static let stepDeclined = "已拒绝"
    public static let stepInterrupted = "已停止"
    public static let changeAdd = "新增"
    public static let changeDelete = "删除"
    public static let changeUpdate = "修改"
    public static let changeRename = "重命名"
    public static let changeFiles = "修改文件"

    public static func exitCode(_ code: String) -> String { "退出码 \(code)" }
    public static func changedFiles(_ count: Int) -> String { "修改了 \(count) 个文件" }
    public static func commandIn(_ directory: String) -> String { "在 \(directory)" }
    public static func diffOf(_ name: String) -> String { "\(name) 的改动" }
    public static func toolCall(_ name: String) -> String { "调用 \(name)" }
    public static func search(_ query: String) -> String { "搜索：\(query)" }

    // MARK: 每一轮的用量

    public static func turnTokens(_ tokens: String) -> String { "本轮 \(tokens) Token" }
    public static func turnInput(_ tokens: String, hit: String) -> String { "输入 \(tokens)（命中 \(hit)）" }
    public static func turnOutput(_ tokens: String) -> String { "输出 \(tokens)" }

    // MARK: 输入条

    public static let composerLabel = "给 Agent 的消息"
    public static let composerPlaceholder = "想让它做什么？比如：看看磁盘和内存用了多少"
    public static let send = "发送"
    public static let stop = "停止"
    public static let allowWrite = "允许修改文件"
    public static let allowWriteOn = "已开启：可以修改这台服务器上的文件"
    public static let allowWriteOff = "只读：不能改文件，命令也不能联网"
    public static let codexDownBlocked = "没连上 Codex 服务，暂时不能发消息"
}
