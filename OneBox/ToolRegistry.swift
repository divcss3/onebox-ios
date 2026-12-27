import OneBoxCore
import OneBoxShell
import SwiftUI
import ToolAgent
import ToolBackup
import ToolBinance
import ToolClash
import ToolFiles
import ToolFund
import ToolMeshRemote
import ToolMonitor
import ToolPlaces
import ToolRewards
import ToolSystem
import ToolV2ex
import ToolWeizhang

// onebox:ios-imports

/// ToolRegistry 是 iOS 端唯一的应用清单，与 Web 的 `registry.ts` 逐项对应，`scripts/ios-parity.test.mjs` 守着。
enum ToolRegistry {
    /// descriptors 每个应用占一行，由脚手架插入、由守卫测试逐行解析，所以保持一行一个应用、不要换格式。
    /// 这些行比 swift-format 的行宽长，所以整个声明不交给它排版。
    // swift-format-ignore
    static let descriptors: [ToolDescriptor] = [
        .init(meta: .init(id: "files", title: "文件管理", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(FilesRootView()) }),
        .init(meta: .init(id: "system", title: "系统管理", requiresAuth: true, superOnly: true, landing: false), makeRoot: { AnyView(SystemRootView()) }),
        .init(meta: .init(id: "monitor", title: "服务器监控", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(MonitorRootView()) }),
        .init(meta: .init(id: "rewards", title: "微软积分", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(RewardsRootView()) }),
        .init(meta: .init(id: "backup", title: "异地备份", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(BackupRootView()) }),
        .init(meta: .init(id: "weizhang", title: "违章举报", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(WeizhangRootView()) }),
        .init(meta: .init(id: "agent", title: "Agent", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(AgentRootView()) }),
        .init(meta: .init(id: "clash", title: "Clash", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(ClashRootView()) }),
        .init(meta: .init(id: "fund", title: "基金", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(FundRootView()) }),
        .init(meta: .init(id: "binance", title: "币安", requiresAuth: true, superOnly: false, landing: true), makeRoot: { AnyView(BinanceRootView()) }),
        .init(meta: .init(id: "places", title: "地点", requiresAuth: true, superOnly: true, landing: false), makeRoot: { AnyView(PlacesRootView()) }),
        .init(meta: .init(id: "mesh-remote", title: "MeshRemote", requiresAuth: true, superOnly: true, landing: false), makeRoot: { AnyView(MeshRemoteRootView()) }),
        .init(meta: .init(id: "v2ex", title: "V2EX", requiresAuth: true, superOnly: false, landing: false), makeRoot: { AnyView(V2exRootView()) }),
        // onebox:ios-tools
    ]
}
