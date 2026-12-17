import Foundation

/// PlacesCopy 是「地点」页上固定的几句中文。这一页只在 iOS 上有（`docs/ios.md` 的「已知差异」），没有 Web 对照，
/// 所以不叫 `*Messages`（那个命名会被 `scripts/ios-app-strings.test.mjs` 当成「要与 Web 逐字一致」的文案）。
/// 页面上的文字尽量少：只留控件的名字、输入框的提示与「找不到」这样的结果反馈。
enum PlacesCopy {
    static let searchPlaceholder = "搜索地点、时间或画面内容"
    static let searchOpen = "搜索"
    static let searchClear = "清除"
    static let searchClose = "收起搜索"
    static let locate = "定位到我的位置"
    static let favorites = "我的收藏"
    static let favorite = "收藏"
    static let unfavorite = "取消收藏"
    static let back = "返回"
    static let play = "播放"
    static let pause = "暂停"
    static let closePlayer = "关闭播放"
    static let showInfo = "显示信息"
    static let noSearchResult = "没有找到相关的照片"
    static let noFavorites = "这里还没有收藏"
    static let noItems = "这里没有照片"
    static let viewAll = "查看全部"
    static let yearAll = "全部"
    static let yearsBar = "按年份查看"
    static let monthAll = "全年"
    static let monthsBar = "按月份查看"
    static let photo = "照片"
    static let video = "视频"
    static let unnamedPlace = "未命名地点"
    static let myLocation = "我的位置"

    static let loadFailureTitle = "地点没能加载"
    static let emptyLibraryTitle = "还没有照片"
    static let emptyLibraryDetail = "影像库里还没有带位置的照片。在电脑上整理好并同步到服务器之后，这里就会出现。"
    static let searching = "正在搜索…"
    static let searchFailureTitle = "搜索暂时用不了"
    static let infoFailureTitle = "信息没能读出来"
    static let unknownCamera = "未知设备"
    static let videoLoading = "正在载入视频…"
    static let videoFailureTitle = "视频没能载入"
    static let videoUnplayable = "这个视频在手机上打不开。"
    static let playbackPosition = "播放进度"
    static let retry = "重试"
    static let locationDenied = "没有定位权限，请在「设置」里允许 OneBox 使用定位。"
    static let locationUnavailable = "暂时定位不到你的位置，请稍后再试。"

    /// bubbleLabel 是地图气泡的朗读文字：地点名加数量。
    static func bubbleLabel(title: String, count: Int) -> String {
        "\(title)，\(count) 项"
    }

    /// viewAllLabel 是右上角「查看全部」的朗读文字：搜索命中的数量跟在后面。
    static func viewAllLabel(count: Int) -> String {
        "查看全部，\(count) 项"
    }

    /// yearLabel 是年份按钮的朗读文字；按钮上写的只有数字。
    static func yearLabel(_ year: Int) -> String {
        "\(year) 年"
    }

    /// monthTitle 是月份按钮上的字，monthLabel 是它的朗读文字。
    static func monthTitle(_ month: Int) -> String {
        "\(month) 月"
    }

    static func monthLabel(_ month: Int) -> String {
        "\(month) 月"
    }

    /// cellLabel 是网格里一格的朗读文字：照片或视频、时间，视频再带时长。
    static func cellLabel(item: MediaItem, time: String) -> String {
        if let seconds = item.kind.duration {
            return "\(video)，\(PlacesFormat.duration(seconds))，\(time)"
        }
        return "\(photo)，\(time)"
    }

    /// rangesCaption 是详情页命中进度条旁的一行字：最多写前三段的起止，多的用「…」带过。
    static func rangesCaption(_ ranges: [MatchRange]) -> String {
        let shown = ranges.prefix(3).map {
            "\(PlacesFormat.playbackTime($0.start))–\(PlacesFormat.playbackTime($0.end))"
        }
        return shown.joined(separator: " · ") + (ranges.count > shown.count ? " …" : "")
    }

    /// rangesLabel 是视频进度条上蓝色片段的朗读文字：列出每一段的起止。
    static func rangesLabel(_ ranges: [MatchRange]) -> String {
        let parts = ranges.map { "\(PlacesFormat.playbackTime($0.start)) 到 \(PlacesFormat.playbackTime($0.end))" }
        return "与搜索相符的片段：\(parts.joined(separator: "、"))"
    }
}
