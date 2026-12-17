import Foundation

/// PlacesCopy 是「地点」页上固定的几句中文。这一页只在 iOS 上有（`docs/ios.md` 的「已知差异」），没有 Web 对照，
/// 所以不叫 `*Messages`（那个命名会被 `scripts/ios-app-strings.test.mjs` 当成「要与 Web 逐字一致」的文案）。
/// 页面上的文字尽量少：只留控件的名字、输入框的提示与「找不到」这样的结果反馈。
enum PlacesCopy {
    static let searchPlaceholder = "搜索地点、城市或内容"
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
    static let showInfo = "显示信息"
    static let noSearchResult = "没有找到相关的照片"
    static let noFavorites = "这里还没有收藏"
    static let viewAll = "查看全部"
    static let yearAll = "全部"
    static let yearsBar = "按年份查看"
    static let photo = "照片"
    static let video = "视频"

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

    /// cellLabel 是网格里一格的朗读文字：照片或视频、时间，视频再带时长。
    static func cellLabel(item: MediaItem, time: String) -> String {
        if let seconds = item.kind.duration {
            return "\(video)，\(PlacesFormat.duration(seconds))，\(time)"
        }
        return "\(photo)，\(time)"
    }
}
