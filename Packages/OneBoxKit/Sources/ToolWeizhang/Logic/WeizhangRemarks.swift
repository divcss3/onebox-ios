import Foundation

/// WeizhangRemarkGroup 是补充描述的一组预设：标题加上整句备注。
public struct WeizhangRemarkGroup: Sendable, Equatable, Identifiable {
    public let title: String
    public let items: [String]

    public var id: String { title }
}

/// WeizhangRemarks 是交警系统里写举报备注的惯用语：违法代码打头，后面是说明。点一条就整句填进补充描述，
/// 所以每条都要在上游的 100 字限制之内（有测试守着）。内容与 Web 的 `remarkPresets.ts` 逐字一致（`scripts/ios-app-strings.test.mjs` 守着）。
public enum WeizhangRemarks {
    /// maxLength 是上游对补充描述的字数限制。
    public static let maxLength = 100

    public static let groups: [WeizhangRemarkGroup] = [
        WeizhangRemarkGroup(
            title: "常用",
            items: [
                "81001起步、转弯、变更车道、靠边停车不按规定使用转向灯",
                "81010 摩托车闯禁",
                "80315占用黄方格超15秒",
                "80760主驾抛洒垃圾（时分秒）",
                "80770乘车人抛洒垃圾",
                "8314D妨碍安全驾驶，如抽烟有位移",
                "8314C手持电话妨碍安全驾驶有位移",
                "8001C进入导向车道不按导向行驶",
                "8003C未交替通行",
                "81030占用导流线行驶",
                "81031跨越、骑轧道路中心黄色实线行驶的",
                "86371占用应急车道行驶",
                "8008F占用路肩行驶",
                "1117违反禁止标线",
                "80106一次变更到不相邻车道",
                "80314占用非机动车道（有位移）",
            ]),
        WeizhangRemarkGroup(
            title: "其他常见违法代码",
            items: [
                "1043变道影响直行车辆",
                "1363加塞",
                "1373逆行",
                "86360闯红灯",
                "8308A未礼让行人",
                "80134乘车人不系安全带",
                "3028乘车人将身体任何部位伸出窗外",
                "8354C转弯不让直行",
                "8312C遇有停车排队等候或者缓慢行驶时强行超车或者占用对向车道的",
                "80131行人在机动车道内兜售物品、散发广告或者乞讨的",
                "1308与对面来车有会车可能时超车的",
                "1103驾驶机动车不按规定会车的",
                "6088左转弯时，未靠路口中心点左转弯的",
                "1355大车不按规定车道行驶",
                "1116驾驶机动车违反禁令标志指示（大车右转必停）",
            ]),
    ]
}
