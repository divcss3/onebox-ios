import Foundation

/// WeizhangMessages 是「违章举报」页上的固定文案，与 Web 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
/// 带数字的句子是函数：数字不同，句子的其余部分仍与 Web 一样。
public enum WeizhangMessages {
    // MARK: 页面

    public static let loadFailureTitle = "无法加载页面"
    public static let profileMissingTitle = "举报人资料还没填完"
    public static let fillProfile = "去填写"
    public static let profileButton = "举报人资料"
    /// moreActions 是 iOS 独有的：Web 页面顶上并排摆着「打点记录」「举报人资料」两个按钮，「选择视频」是右下角悬浮按钮；
    /// iOS 把「选择视频」与「举报人资料」收进导航栏右侧的菜单，菜单按钮要有个名字。
    public static let moreActions = "更多操作"
    public static let retry = "重试"

    public static func profileMissingDetail(_ count: Int) -> String {
        "还差 \(count) 项。不填完，举报只能保存，提交不出去。"
    }

    // MARK: 标签

    public static let tabsLabel = "举报"
    public static let tabLocal = "待提交"
    public static let tabPending = "受理中"
    /// tabSuccess 是 iOS 独有的：分段控件在窄屏上写全「审核通过」会把角标截成省略号；Web 标签栏更宽，仍用「审核通过」。
    public static let tabSuccess = "通过"
    /// tabFailed 是 iOS 独有的：同上，短写成「未通过」以留出角标宽度。
    public static let tabFailed = "未通过"

    // MARK: 待提交的举报

    public static let reportsFailureTitle = "无法加载举报"
    public static let reportsEmpty = "还没有保存的举报。"
    public static let submittingNow = "正在提交…"
    public static let submittedOne = "举报已提交，可在「受理中」查看进度"

    public static func submittedMany(_ count: Int) -> String {
        "\(count) 条举报已提交，可在「受理中」查看进度"
    }

    public static func autoSubmitAt(_ time: String) -> String {
        "将在 \(time) 自动提交"
    }

    public static func retryAt(attempts: Int, time: String) -> String {
        "已失败 \(attempts) 次，将在 \(time) 自动重试"
    }

    public static func noMoreRetry(attempts: Int) -> String {
        "已失败 \(attempts) 次，不会再自动重试"
    }

    // MARK: 待提交的举报：操作

    public static let viewDetail = "详情"
    public static let submitNow = "立即举报"
    public static let submitAgain = "重新举报"
    public static let confirmSubmit = "确认举报"
    public static let submitStarted = "已开始提交"

    /// 下面四句是给读屏软件的：同一页上有好几张卡片，按钮要说明是哪一张的（与 Web 的 `aria-label` 一致）。
    public static func viewDetailLabel(plate: String) -> String {
        "查看详情 \(plate)"
    }

    public static func cancelSubmitLabel(plate: String) -> String {
        "取消举报 \(plate)"
    }

    public static func cancelDeleteLabel(plate: String) -> String {
        "取消删除 \(plate)"
    }

    public static func actionLabel(_ title: String, plate: String) -> String {
        "\(title) \(plate)"
    }

    // MARK: 举报详情

    public static let edit = "编辑"
    public static let editReportTitle = "编辑举报"
    public static let saveChanges = "保存修改"
    public static let savedChanges = "已保存修改"

    public static func detailTitle(plate: String, type: String) -> String {
        "\(plate) · \(type)"
    }

    public static let detailTime = "违法时间"
    public static let detailType = "违法类型"
    public static let detailPlate = "车牌"
    public static let detailAddress = "违法地址"
    public static let detailLocate = "定位地址"
    public static let detailCoordinates = "坐标"
    public static let detailDescription = "补充描述"
    public static let detailClip = "视频片段"
    public static let detailSource = "原视频"
    public static let detailCreated = "保存时间"
    public static let detailPlanned = "计划提交"
    public static let detailSubmitted = "提交时间"
    public static let detailExpires = "视频保留至"
    public static let detailError = "失败原因"
    public static let detailReportNumber = "举报编号"
    public static let detailQueryCode = "查询码"
    public static let detailReportedAt = "举报时间"
    public static let detailReason = "未通过原因"

    public static func detailPlateValue(plate: String, type: String) -> String {
        "\(plate)（\(type)）"
    }

    public static func detailClipValue(start: String, end: String, span: String) -> String {
        "\(start) 至 \(end)（\(span)）"
    }

    public static func detailSourceValue(name: String, size: String) -> String {
        "\(name)（\(size)）"
    }

    /// videoLoading 是 iOS 独有的：Web 的 `<video>` 边下边播，没有「下载中」这个状态；这里要先把整段视频下载下来再播。
    public static let videoLoading = "正在下载视频…"
    /// videoLabel 是 iOS 独有的：`<video>` 在浏览器里靠自带的控件认出来，这里的播放器要自己说明是什么。
    public static let videoLabel = "已截取的视频"
    /// videoFailedTitle 是 iOS 独有的：浏览器出错时自己在 `<video>` 上画控件，这里下载失败要自己说，并给一个重试。
    public static let videoFailedTitle = "无法加载视频"

    // MARK: 上游的举报记录

    public static let recordsUnreadyTitle = "还不能查看举报记录"
    public static let recordsUnreadyDetail = "要在「举报人资料」里填上 token、id_card_eq 和 queryToken。"
    public static let recordsRefresh = "刷新"
    public static let recordsFailureTitle = "无法加载举报记录"
    public static let recordsEmptyPending = "没有受理中的举报。"
    public static let recordsEmptySuccess = "没有审核通过的举报。"
    public static let recordsEmptyFailed = "没有审核未通过的举报。"
    public static let recordsNoMore = "没有更多了"

    /// recordsEmpty 是某一类记录为空时的话；`status` 是上游的状态码，页面只会问 `0`、`3`、`4`，别的码没有现成的话，就什么也不说。
    public static func recordsEmpty(status: String) -> String? {
        switch status {
        case "0": recordsEmptyPending
        case "3": recordsEmptySuccess
        case "4": recordsEmptyFailed
        default: nil
        }
    }

    public static func recordsTotal(_ count: Int) -> String {
        "共 \(count) 条"
    }

    public static func recordsMoreFailure(_ reason: String) -> String {
        "加载更多失败：\(reason)"
    }

    public static func reportedAt(_ time: String) -> String {
        "举报时间 \(time)"
    }

    public static func reportNumber(_ number: String) -> String {
        "举报编号 \(number)"
    }

    public static func queryCode(_ code: String) -> String {
        "查询码 \(code)"
    }

    public static func failureReason(_ reason: String) -> String {
        "未通过原因：\(reason)"
    }

    // MARK: 状态

    public static let statusScheduled = "待提交"
    public static let statusSubmitting = "提交中"
    public static let statusFailed = "提交失败"
    public static let statusSubmitted = "已提交"
    public static let statusAccepting = "受理中"
    public static let statusPassed = "审核通过"
    public static let statusRejected = "审核未通过"

    // MARK: 举报人资料

    public static let profileTitle = "举报人资料"
    public static let profileDescription = "提交举报时以你的名义使用。内容直接显示，改完点保存；把某一项清空再保存，就是清除它。"
    public static let profileOptionalTitle = "查看举报记录（选填）"
    public static let profileOptionalNote =
        "只用来在页面上查看「受理中」「审核通过」「审核未通过」的举报记录，不填也能提交举报。到官方小程序的「举报记录」页抓一次请求：id_card_eq 在 filter_map 里，queryToken 在请求体里；token 要和上面填的是同一个。"
    public static let save = "保存"
    public static let close = "关闭"
    public static let saved = "已保存"

    // MARK: 常用违法地址

    public static let presetsTitle = "常用违法地址"
    public static let presetsDescription = "点「使用」把地址填进违法地址；也可以在这里新增、修改和删除。"
    public static let presetsEmpty = "还没有常用地址。"
    public static let presetNewLabel = "新增地址"
    public static let presetEditLabel = "修改地址"
    public static let presetAdd = "添加"
    public static let presetUse = "使用"
    public static let presetEdit = "编辑"
    /// delete、confirmDelete、cancel 与 deleted 是常用地址与待提交的举报共用的：两处的删除都是点两下，第二下才真删。
    public static let delete = "删除"
    public static let confirmDelete = "确认删除"
    public static let cancel = "取消"
    public static let deleted = "已删除"
    /// presetMaxLength 与 Web 输入框的 `maxlength` 一致。
    public static let presetMaxLength = 200

    // MARK: 常用备注

    public static let remarksTitle = "常用备注"
    public static let remarksDescription = "点一条，整句填进补充描述；补充描述里原来写的内容会被替换。"

    // MARK: 新建举报：选视频、上传与识别

    public static let pickVideo = "选择视频"
    public static let giveUp = "放弃"
    public static let confirmGiveUp = "确认放弃"
    public static let giveUpLabel = "放弃这个视频"
    public static let cancelGiveUpLabel = "取消放弃"
    public static let uploadLabel = "上传"
    public static let uploadProgressLabel = "视频上传进度"
    public static let uploaded = "已上传"
    public static let recognitionLabel = "识别"
    public static let recognizing = "正在识别画面里的时间和位置…"
    public static let recognizeCurrent = "重新识别当前画面"
    public static let readoutTime = "识别时间"
    public static let readoutPlace = "识别位置"
    public static let notRecognized = "没有识别出"

    public static let uploadFailed = "视频上传失败，请重试"
    public static let uploadIncomplete = "视频没有传完整，请重新选择视频再试"
    public static let recognitionFailed = "识别失败，请手动填写"
    public static let recognizedBoth = "已识别时间和位置，请核对"
    public static let recognizedTimeOnly = "已识别时间，没有识别出位置，可在地图上点选"
    public static let recognizedPlaceOnly = "已识别位置，没有识别出时间，请手动填写"
    public static let recognizedNothing = "没有识别出时间和位置，请手动填写，也可在地图上点选"

    public static func videoTooLarge(gigabytes: Int) -> String {
        "视频太大了，最大 \(gigabytes) GB"
    }

    public static func uploadProgress(percent: Int, sent: String, total: String) -> String {
        "\(percent)%（\(sent) / \(total)）"
    }

    public static func ocrRead(_ text: String) -> String {
        "OCR 读到：\(text)"
    }

    public static func readoutPlaceValue(lng: String, lat: String) -> String {
        "经度 \(lng)，纬度 \(lat)"
    }

    // MARK: 读视频与取画面

    public static let videoSeekFailed = "视频定位失败，请重试"
    public static let frameEncodeFailed = "无法从视频里取出画面"
    public static let videoUnsupported = "不支持这个视频的格式或编码"
    public static let videoDamaged = "解码失败，文件可能不完整"

    /// videoUnreadable 是 iOS 独有的：Web 说的是「浏览器打不开」并建议换浏览器，这里读视频的是系统的解码器，没有浏览器可换。
    public static let videoUnreadable = "这个视频打不开（可能是格式或编码不支持，或文件不完整），请换一个视频再试"
    /// videoProtected 是 iOS 独有的：系统会拒绝读受保护的视频，浏览器的错误码里没有这一类。
    public static let videoProtected = "视频受保护，不能读取"

    public static func videoErrorCode(_ detail: String) -> String {
        "（系统错误码 \(detail)）"
    }

    // MARK: 选视频的来源

    /// importFailed 是 iOS 独有的：Web 的文件选择框直接给出文件，不存在「从相册或文件里取出来」这一步会失败。
    public static let importFailed = "无法读取选中的视频，请重试"
    /// importing 是 iOS 独有的，原因同上：几 GB 的视频拷进 App 要几秒。
    public static let importing = "正在读取视频…"

    /// pickFromPhotos 是 iOS 独有的：Web 用浏览器自带的文件选择框，iOS 要先选从相册还是从「文件」里选。
    public static let pickFromPhotos = "照片与视频"
    /// pickFromFiles 是 iOS 独有的，原因同上。
    public static let pickFromFiles = "文件"

    // MARK: 新建举报：违法位置

    public static let locationTitle = "违法位置"
    public static let mapUnavailable =
        "还没有设置腾讯地图的 Key，地图和地址查询暂时用不了。请管理员先到「系统管理」页填写 WebService Key。"
    public static let mapLoading = "正在加载地图…"
    public static let mapFailed = "地图加载失败"
    public static let locating = "正在定位…"
    public static let relocate = "定位"
    public static let pickLocation = "点击地图，选择违法发生的位置（可选）"
    public static let addressUnknown = "没有查到这个位置的地址"
    public static let locateFailed = "定位失败，请重试"

    /// mapLabel 是 iOS 独有的：Web 的说明里还讲了 Ctrl 加滚轮与方向键，手机上没有这些操作。
    public static let mapLabel = "地图：点击选择违法位置；拖动移动地图，双指张开或捏合缩放"
    /// mapZoomValue 是 iOS 独有的：读屏软件读地图时带上现在的缩放级别，上下滑动调整它；Web 的地图没有这个读数。
    public static func mapZoomValue(_ level: Int) -> String {
        "缩放级别 \(level)"
    }

    /// mapMoveUp 是 iOS 独有的：Web 用方向键移动地图，读屏软件用「操作」菜单里的这几项代替键盘。
    public static let mapMoveUp = "地图向上移"
    /// mapMoveDown 是 iOS 独有的，原因同上。
    public static let mapMoveDown = "地图向下移"
    /// mapMoveLeft 是 iOS 独有的，原因同上。
    public static let mapMoveLeft = "地图向左移"
    /// mapMoveRight 是 iOS 独有的，原因同上。
    public static let mapMoveRight = "地图向右移"
    /// mapZoomIn 是 iOS 独有的：Web 用加号键缩放，原因同上。
    public static let mapZoomIn = "放大地图"
    /// mapZoomOut 是 iOS 独有的：Web 用减号键缩放，原因同上。
    public static let mapZoomOut = "缩小地图"
    /// mapChooseCenter 是 iOS 独有的：Web 用回车键选取地图中心，原因同上。
    public static let mapChooseCenter = "选取地图中心"

    // MARK: 新建举报：举报信息

    public static let reportInfoTitle = "举报信息"
    public static let fieldIllegalTime = "违法时间"
    public static let illegalTimePlaceholder = "2026-11-20 10:00:00"
    public static let fieldReportType = "违法类型"
    public static let fieldCarNum = "车牌号"
    public static let fieldCarType = "车牌类型"
    public static let fieldIllegalAddr = "违法地址"
    public static let fieldLocateAddr = "定位地址"
    public static let fieldDescription = "补充描述"
    public static let plateHint = "也可以直接粘贴车牌截图来自动识别"
    public static let usual = "常用"
    public static let manageAddresses = "管理常用违法地址"
    public static let pickRemark = "选择常用备注"
    public static let plateRecognizing = "正在识别车牌…"
    public static let plateNotFound = "没有识别出车牌，请手动填写"
    public static let plateReading = "识别车牌"

    /// platePhotos 是 iOS 独有的：Web 只能粘贴图片，手机上还可以直接从相册里选一张车牌图。
    public static let platePhotos = "从相册选车牌图"
    /// plateImageUnreadable 是 iOS 独有的：Web 粘贴的一定是图片，手机上从相册选的东西可能读不出来。
    public static let plateImageUnreadable = "这张图片读不出来，请换一张再试"

    public static func descriptionCount(_ count: Int, max: Int) -> String {
        "\(count) / \(max)"
    }

    // MARK: 新建举报：校验与保存

    public static let errorVideo = "请先选择视频"
    public static let errorIllegalTime = "请填写违法时间"
    public static let errorIllegalTimeFormat = "时间格式应为 2026-11-20 10:00:00"
    public static let errorClip = "结束点要在开始点之后"
    public static let errorCarNum = PlateValidation.errorMessage
    public static let errorIllegalAddr = "请填写违法地址"
    public static let problemsTitle = "还有几项没有完成："
    public static let saveHintUploadFailed = "视频没有传完，请先点上面的“重试”"

    public static func errorShots(need: Int, have: Int) -> String {
        "需要截取 \(need) 张图片（已有 \(have) 张）"
    }

    public static func errorDescription(max: Int) -> String {
        "补充描述最多 \(max) 个字"
    }

    public static func saveHintUploading(percent: Int) -> String {
        "视频还在上传（\(percent)%），传完才能保存"
    }

    public static func savedSchedule(_ time: String) -> String {
        "已保存，将在 \(time) 自动提交"
    }

    // MARK: 新建举报：播放、起止点与截图

    /// playerLabel 是 iOS 独有的：Web 的 `<video>` 元素没有名字，读屏软件靠旁边的播放控件认出它；这里的画面层要自己说明是什么。
    public static let playerLabel = "视频画面"
    public static let playbackPosition = "播放位置"
    public static let play = "播放"
    public static let pause = "暂停"
    public static let markStart = "设为起点"
    public static let markEnd = "设为终点"
    public static let shotsFull = "已截满，要换的话先删掉一张。"
    public static let captureFailed = "截图失败，请重试"

    public static func nudgeBack(_ seconds: String) -> String {
        "左 \(seconds)s"
    }

    public static func nudgeForward(_ seconds: String) -> String {
        "右 \(seconds)s"
    }

    public static func clipRange(start: String, end: String) -> String {
        "起点 \(start) · 终点 \(end)"
    }

    public static func clipInvalid(range: String) -> String {
        "\(range) · 终点要在起点之后"
    }

    public static func clipSummary(range: String, span: String, size: String) -> String {
        "\(range) · 共 \(span)\(size)"
    }

    public static func clipSizeEstimate(_ size: String) -> String {
        "，约 \(size)"
    }

    public static func clipTooLarge(estimate: String, limit: String) -> String {
        "这一段预计有 \(estimate)，超过了 \(limit) 的上限，请把起点和终点靠近一些。"
    }

    public static func captureButton(count: Int, total: Int) -> String {
        "截取当前画面（\(count)/\(total)）"
    }

    public static func shotEmpty(_ number: Int) -> String {
        "第 \(number) 张"
    }

    public static func shotEnlarge(_ number: Int) -> String {
        "放大第 \(number) 张截图"
    }

    public static func shotDelete(_ number: Int) -> String {
        "删除第 \(number) 张截图"
    }

    public static func shotTitle(_ number: Int) -> String {
        "第 \(number) 张截图"
    }

    public static func shotDetail(time: String, width: Int, height: Int) -> String {
        "视频 \(time) 处 · \(width)×\(height)"
    }

    // MARK: 打点记录

    public static let marksTitle = "打点记录"
    public static let marksDescription = "驾驶员按下遥控器时，ESP32 记下的时刻。北京时间，新的在前。"
    public static let marksLoadFailureTitle = "无法加载打点记录"
    public static let marksEmpty = "还没有打点记录。"
    public static let marksRefresh = "刷新"
    public static let marksClear = "清空"

    public static func marksCount(_ count: Int) -> String {
        "共 \(count) 条"
    }

    public static func marksCleared(_ count: Int) -> String {
        "已清空 \(count) 条"
    }

    public static func marksConfirmClear(_ count: Int) -> String {
        "确认清空 \(count) 条"
    }

    public static func marksDeleteLabel(_ time: String) -> String {
        "删除 \(time)"
    }

    // MARK: 设备蓝牙

    public static let deviceTitle = "设备蓝牙"
    public static let deviceConnect = "连接设备"
    public static let deviceChangePasscode = "更换口令"
    public static let deviceForgetPasscode = "忘掉口令"
    public static let devicePasscodeLabel = "蓝牙口令"
    /// devicePasscodeHint 是 iOS 独有的：Web 写的是「只记在这台设备的浏览器里」，这里记在手机的钥匙串里。
    public static let devicePasscodeHint = "固件 secrets.h 里的 WZ_BLE_AUTH_TOKEN，只记在这台手机的钥匙串里"
    /// devicePasscodeSaveFailed 是 iOS 独有的：浏览器存不下口令时静默地只在本次打开里有效，钥匙串写失败要明说，不然用户以为存好了。
    public static let devicePasscodeSaveFailed = "口令没能存进钥匙串，这次连接之后需要重新输入"
    /// deviceHowTo 是 iOS 独有的：Web 说的是弹出的蓝牙列表与「本窗口会先收起」，这里由 App 自己找名字以 Weizhang 开头的设备，没有列表。
    public static let deviceHowTo =
        "用法：点「连接设备」，等几秒，App 会找到名字以 Weizhang 开头的设备并连上；连上后「上报并清除」会把设备上的记录报给云服务，再从设备上删掉。设备同一时刻只接一个连接，小程序连着时这里连不上。"
    public static let deviceReport = "上报并清除"
    public static let deviceRefresh = "刷新"
    public static let deviceClear = "清空设备"
    public static let deviceDisconnect = "断开"
    public static let deviceEmpty = "设备上没有记录。"
    public static let deviceUnknownTime = "时间未知"
    public static let deviceNotConnected = "未连接"
    public static let deviceConnecting = "正在连接…"
    public static let deviceReporting = "正在上报…"
    public static let deviceRefreshing = "正在刷新…"
    public static let deviceClearing = "正在清空…"
    public static let deviceRemoving = "正在删除…"
    public static let deviceFull = "设备存储已满，新的按键不会再记录，尽快上报或清空"
    public static let deviceLost = "蓝牙已断开：设备可能重启了或离手机太远，点「连接设备」重新连接"
    public static let deviceNoRecords = "设备上没有记录"
    public static let deviceDelete = "删除"

    public static func deviceConnected(_ name: String) -> String {
        "已连接 \(name)"
    }

    public static func deviceInfo(id: String, count: Int, capacity: Int, unknown: Int) -> String {
        let suffix = unknown > 0 ? "，\(unknown) 条时间未知" : ""
        return "设备 \(id) · 共 \(count) / \(capacity) 条\(suffix)"
    }

    public static func deviceConfirmClear(_ count: Int) -> String {
        "设备上的 \(count) 条记录会被删除，没上报的将丢失，不能恢复。"
    }

    public static func deviceConfirmClearButton(_ count: Int) -> String {
        "确认清空 \(count) 条"
    }

    public static func deviceDeleteLabel(_ id: Int) -> String {
        "从设备上删除 #\(id)"
    }

    public static func deviceCleared(_ count: Int) -> String {
        "已清空设备上的 \(count) 条记录"
    }

    public static func deviceReported(uploaded: Int, duplicated: Int, removed: Int) -> String {
        let existing = duplicated > 0 ? "（其中 \(duplicated) 条云端已有）" : ""
        return "已上报 \(uploaded) 条\(existing)，已从设备删除 \(removed) 条"
    }

    public static func deviceReportFailure(_ failure: String) -> String {
        "后面的没报成：\(failure)，仍留在设备上"
    }

    public static func deviceReportLeftover(_ count: Int) -> String {
        "还有 \(count) 条留在设备上，再点一次继续上报"
    }

    public static func deviceReportSkipped(_ count: Int) -> String {
        "另有 \(count) 条时间未知没有上报，仍留在设备上（设备对过时之后再按的才有时间）"
    }

    public static func deviceAllUnknown(_ count: Int) -> String {
        "设备上 \(count) 条记录的时间都未知，没有可上报的（设备对过时之后再按的才有时间）"
    }

    public static func deviceUploadedNotDeleted(uploaded: Int, reason: String) -> String {
        "已上报 \(uploaded) 条，但从设备上删除时失败（\(reason)）。再上报一次即可，云端会自动去重"
    }

    // MARK: 蓝牙的失败

    /// bleUnsupported 是 iOS 独有的：Web 说的是浏览器不支持 Web 蓝牙并讲怎么装 Beacio，这里是这台设备（模拟器）没有蓝牙。
    public static let bleUnsupported = "这台设备没有可用的蓝牙（模拟器上没有蓝牙，请在真机上连接设备）"
    public static let bleCancelled = "没有选择设备"
    /// bleAdapterUnavailable 是 iOS 独有的：Web 说的是「允许浏览器（Beacio）使用蓝牙」，这里是系统「设置」里给 OneBox 的授权。
    public static let bleAdapterUnavailable = "蓝牙不可用，或者没有授权：打开手机蓝牙，并在「设置」里允许 OneBox 使用蓝牙后再试"
    public static let bleConnectFailed = "连不上设备，请靠近设备后重试"
    public static let bleNotOurDevice = "这台设备不是违章打点（蓝牙服务对不上）"
    public static let bleWriteFailed = "蓝牙发送失败，请重试"
    public static let bleDisconnected = "蓝牙已断开"
    public static let bleTimeout = "设备没有回应，请靠近设备后重试"
    public static let bleAuthFailed = "蓝牙口令不对：要和固件 secrets.h 里的 WZ_BLE_AUTH_TOKEN 一致"
    public static let bleBadCommand = "设备没看懂这条命令，固件版本可能太旧，重新烧录最新固件"
    public static let bleNotFound = "设备上没有这条记录"
    public static let bleSaveFailed = "设备写存储失败，请重试"
    public static let bleNoDeviceID = "设备没有报告自己的编号，无法上报"
    public static let bleUploadedNotDeleted = "已上报，但没能从设备上删除，再上报一次即可，云服务会自动去重"
    public static let bleAlreadyConnected = "蓝牙已经连着了"
}
