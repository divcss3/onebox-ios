import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolMonitor

/// Windows 主机的页面文字、规格、环境摘要与电源文案，逐条对应 Web 的 `WindowsMonitor.vue`、
/// `WindowsPowerButton.vue` 与 `EnvironmentSection.vue`。
struct WindowsPresentationTests {
    // MARK: 状态胶囊与提示

    @Test("状态胶囊：在线写主机名、在线时长与系统；尚未连接与离线各有写法")
    func pill() {
        #expect(WindowsPresentation.pill(nil) == "")
        #expect(WindowsPresentation.pill(makeWindowsStatus()) == "DEV-PC · 在线 7 小时 22 分钟 · Windows 11 Pro 23H2")
        #expect(
            WindowsPresentation.pill(
                makeWindowsStatus(online: false, lastSeen: 0, agentVersion: "", mac: "", snapshot: nil))
                == "主力机 · 尚未连接")
        let offlineSnapshot = try? makeWindowsSnapshot {
            $0.set("age", 125)
        }
        let offline = makeWindowsStatus(online: false, lastSeen: monitorNow - 125, snapshot: offlineSnapshot)
        #expect(WindowsPresentation.pill(offline) == "DEV-PC · 离线 · 上次上报 2 分钟 5 秒前")
    }

    @Test("圆点语气：在线绿色、掉线灰色、从未连接警告色")
    func pillTone() {
        #expect(WindowsPresentation.pillTone(makeWindowsStatus(), everConnected: true) == .ok)
        let offline = makeWindowsStatus(online: false)
        #expect(WindowsPresentation.pillTone(offline, everConnected: true) == .idle)
        let never = makeWindowsStatus(online: false, lastSeen: 0, snapshot: nil)
        #expect(WindowsPresentation.pillTone(never, everConnected: false) == .warn)
        #expect(WindowsPresentation.pillTone(nil, everConnected: false) == .warn)
    }

    @Test("离线说明只在离线且收到过上报时出现")
    func offlineNotice() {
        #expect(WindowsPresentation.offlineNotice(makeWindowsStatus()) == nil)
        let offlineSnapshot = try? makeWindowsSnapshot {
            $0.set("age", 125)
        }
        let offline = makeWindowsStatus(online: false, snapshot: offlineSnapshot)
        #expect(
            WindowsPresentation.offlineNotice(offline)
                == "Windows 当前离线，下面是 2 分钟 5 秒前最后一次上报的数据；在线状态恢复后会自动刷新。")
        #expect(
            WindowsPresentation.offlineNotice(
                makeWindowsStatus(online: false, lastSeen: 0, snapshot: nil)) == nil)
    }

    @Test("端口说明：监听出错优先，其次没打开或没配置；在线时不打扰")
    func channelNotice() {
        let error = makeWindowsStatus(
            online: false, channel: makeWindowsChannel(listening: false, listenError: "端口被占用", keySet: true))
        #expect(
            WindowsPresentation.channelNotice(error)
                == "Windows 上报端口没有在监听：端口被占用。请到「系统管理 → Windows 主机」检查监听地址和设备密钥。")

        let notOpen = makeWindowsStatus(online: false, channel: makeWindowsChannel(listening: false, keySet: true))
        #expect(
            WindowsPresentation.channelNotice(notOpen)
                == "还没有打开 Windows 上报端口：请到「系统管理 → Windows 主机」填写监听地址与设备密钥，然后启动 Windows 程序。")

        let notConfigured = makeWindowsStatus(
            online: false, channel: makeWindowsChannel(listening: false, keySet: false))
        #expect(
            WindowsPresentation.channelNotice(notConfigured)
                == "还没有配置 Windows 上报端口：请到「系统管理 → Windows 主机」填写监听地址和设备密钥，然后在 Windows 上启动 OneBox Windows 程序。")

        #expect(WindowsPresentation.channelNotice(makeWindowsStatus()) == nil)
        let onlineWithError = makeWindowsStatus(
            channel: makeWindowsChannel(listening: false, listenError: "端口被占用"))
        #expect(WindowsPresentation.channelNotice(onlineWithError) == nil)
        #expect(WindowsPresentation.channelNotice(nil) == nil)
    }

    @Test("在线却超过十秒没有上报时提醒；离线与新鲜读数不提醒")
    func staleNote() throws {
        let staleSnapshot = try makeWindowsSnapshot { $0.set("age", 12) }
        let stale = makeWindowsStatus(snapshot: staleSnapshot)
        #expect(
            WindowsPresentation.staleNote(stale)
                == "Windows 已超过 12 秒没有上报新数据，下面的读数可能已经过期。")
        #expect(WindowsPresentation.staleNote(makeWindowsStatus()) == nil)
        let offline = makeWindowsStatus(online: false, snapshot: staleSnapshot)
        #expect(WindowsPresentation.staleNote(offline) == nil)
    }

    // MARK: 规格

    @Test("Windows 规格八行：系统版本、虚拟内存、系统盘与程序版本")
    func specs() throws {
        let status = makeWindowsStatus(snapshot: try makeWindowsSnapshot())
        let rows = WindowsPresentation.specs(status)
        #expect(
            rows.map(\.label)
                == ["主机名", "操作系统", "系统版本", "处理器", "内存总量", "系统盘", "在线时长", "程序版本"])
        #expect(
            rows.map(\.value) == [
                "DEV-PC",
                "Windows 11 Pro 23H2",
                "10.0.22631",
                "8 物理核心 / 16 逻辑核心",
                "8.0 GB + 2.0 GB 虚拟内存",
                "C: · 100.0 GB（已用 40.0 GB）",
                "7 小时 22 分钟",
                "0.1.0",
            ])
    }

    @Test("读不到的版本、没有分区、没有程序版本时写破折号，内存不带虚拟内存")
    func specsWithMissingValues() throws {
        let snapshot = try makeWindowsSnapshot {
            $0.set("host.kernel", "")
            $0.set("memory.swap_total", 0)
            $0.set("disk.partitions", [JSONObject]())
        }
        let rows = WindowsPresentation.specs(makeWindowsStatus(agentVersion: "", snapshot: snapshot))
        #expect(rows.first { $0.id == "kernel" }?.value == "—")
        #expect(rows.first { $0.id == "memory" }?.value == "8.0 GB")
        #expect(rows.first { $0.id == "mount" }?.value == "—")
        #expect(rows.first { $0.id == "agent" }?.value == "—")
    }

    @Test("系统盘优先认盘符，没有盘符时取第一个分区")
    func specsPickSystemPartition() throws {
        let snapshot = try makeWindowsSnapshot {
            $0.set(
                "disk.partitions",
                [
                    ["mount": "D:", "total": gib, "used": 0.5 * gib, "percent": 50] as JSONObject,
                    ["mount": "C:", "total": 2 * gib, "used": gib, "percent": 50] as JSONObject,
                ])
        }
        let rows = WindowsPresentation.specs(makeWindowsStatus(snapshot: snapshot))
        #expect(rows.first { $0.id == "mount" }?.value == "D: · 1.0 GB（已用 512.0 MB）")

        let noDrive = try makeWindowsSnapshot {
            $0.set(
                "disk.partitions",
                [
                    ["mount": "/system", "total": gib, "used": 0.5 * gib, "percent": 50] as JSONObject
                ])
        }
        let fallback = WindowsPresentation.specs(makeWindowsStatus(snapshot: noDrive))
        #expect(fallback.first { $0.id == "mount" }?.value == "/system · 1.0 GB（已用 512.0 MB）")
    }

    @Test("从没上报过时没有规格行")
    func specsWithoutSnapshot() {
        #expect(
            WindowsPresentation.specs(
                makeWindowsStatus(online: false, lastSeen: 0, agentVersion: "", snapshot: nil)
            ).isEmpty)
    }

    // MARK: 环境与能耗（Windows 插座）

    @Test("Windows 摘要三格：实时功率、今日用电、本月用电与固定小字")
    func windowsSummary() {
        let summary = EnvironmentPresentation.windowsSummary(status: makeMeterStatus())
        #expect(summary.power == "48.2 W")
        #expect(summary.powerSub == "今日 0.512 kWh")
        #expect(summary.powerTone == .ok)
        #expect(summary.today == "0.512 kWh")
        #expect(summary.month == "12.345 kWh")

        let empty = EnvironmentPresentation.windowsSummary(status: nil)
        #expect(empty.power == "—")
        #expect(empty.powerSub == "今日 —")
        #expect(empty.powerTone == .idle)
        #expect(empty.today == "—")
        #expect(empty.month == "—")
    }

    @Test("Windows 摘要的固定标签与 Web 一致")
    func windowsSummaryLabels() {
        #expect(WindowsMessages.envTodayUsage == "今日用电")
        #expect(WindowsMessages.envMonthUsage == "本月用电")
        #expect(WindowsMessages.envTodayTotal == "今日累计")
        #expect(WindowsMessages.envMonthTotal == "本月累计")
    }

    // MARK: Windows 电源

    @Test("电源按钮、后果与提示逐字取自 Web；系统确认框标题是 iOS 独有")
    func powerWords() {
        #expect(WindowsPowerPresentation.label(.wake) == "开机 / 唤醒 Windows")
        #expect(WindowsPowerPresentation.label(.reboot) == "重启 Windows")
        #expect(WindowsPowerPresentation.label(.shutdown) == "关闭 Windows")
        #expect(WindowsPowerPresentation.label(.sleep) == "睡眠 Windows")
        #expect(WindowsPowerPresentation.hint(.wake).contains("网络唤醒包"))
        #expect(WindowsPowerPresentation.hint(.reboot).contains("没保存的内容可能丢失"))
        #expect(WindowsPowerPresentation.hint(.shutdown).contains("关机后这里只能再发网络唤醒包"))
        #expect(WindowsPowerPresentation.hint(.sleep).contains("进入睡眠"))
        #expect(WindowsPowerPresentation.sent(.wake) == "已发出网络唤醒包，Windows 上线后这里会自动显示在线")
        #expect(WindowsPowerPresentation.sent(.reboot) == "已发出重启请求，Windows 下次上报时会收到并执行")
        #expect(WindowsPowerPresentation.sent(.shutdown) == "已发出关机请求，Windows 下次上报时会收到并执行")
        #expect(WindowsPowerPresentation.sent(.sleep) == "已发出睡眠请求，Windows 下次上报时会收到并执行")
        #expect(WindowsPowerPresentation.confirmAlertTitle(.wake) == "唤醒 Windows？")
        #expect(WindowsPowerPresentation.confirmAlertTitle(.reboot) == "重启 Windows？")
        #expect(WindowsPowerPresentation.confirmAlertTitle(.shutdown) == "关闭 Windows？")
        #expect(WindowsPowerPresentation.confirmAlertTitle(.sleep) == "睡眠 Windows？")
    }

    @Test("macOS 卡片的状态文字、语气与按钮文案逐字取自 Web；系统确认框标题是 iOS 独有")
    func macosPresentation() {
        #expect(MacosPresentation.statusText(nil) == "正在加载…")
        #expect(MacosPresentation.statusText(makeWindowsStatus(online: false)) == "Windows 不在线")
        #expect(MacosPresentation.statusText(makeWindowsStatus(macosOnline: nil)) == "探测中…")
        #expect(MacosPresentation.statusText(makeWindowsStatus(macosOnline: true)) == "在线")
        #expect(MacosPresentation.statusText(makeWindowsStatus(macosOnline: false)) == "离线")
        #expect(MacosPresentation.statusTone(nil) == .idle)
        #expect(MacosPresentation.statusTone(makeWindowsStatus(online: false)) == .idle)
        #expect(MacosPresentation.statusTone(makeWindowsStatus(macosOnline: nil)) == .warn)
        #expect(MacosPresentation.statusTone(makeWindowsStatus(macosOnline: true)) == .ok)
        #expect(MacosPresentation.statusTone(makeWindowsStatus(macosOnline: false)) == .idle)
        #expect(MacosPresentation.canManage(nil) == false)
        #expect(MacosPresentation.canManage(makeWindowsStatus(online: false)) == false)
        #expect(MacosPresentation.canManage(makeWindowsStatus(online: true)) == true)
        #expect(MacosPresentation.label(.start) == "启动 macOS")
        #expect(MacosPresentation.label(.stop) == "关机 macOS")
        #expect(MacosPresentation.sent(.start) == "已发出启动 macOS 的请求，Windows 下次上报时会收到并执行")
        #expect(MacosPresentation.sent(.stop) == "已发出关机 macOS 的请求，Windows 下次上报时会收到并执行")
        #expect(MacosPresentation.confirmAlertTitle(.start) == "启动 macOS？")
        #expect(MacosPresentation.confirmAlertTitle(.stop) == "关机 macOS？")
        #expect(MacosPresentation.pendingText(nil) == nil)
    }

    @Test("弹层说明、MAC、待领命令与开关机分支")
    func powerState() {
        let online = makeWindowsStatus()
        #expect(WindowsPowerPresentation.description(status: online, hostname: "DEV-PC") == "DEV-PC · 请确认操作")
        #expect(
            WindowsPowerPresentation.description(status: makeWindowsStatus(online: false), hostname: "DEV-PC")
                == "DEV-PC · 当前不在线")
        #expect(WindowsPowerPresentation.hasMAC(online))
        #expect(!WindowsPowerPresentation.hasMAC(makeWindowsStatus(mac: "")))
        #expect(!WindowsPowerPresentation.hasMAC(nil))
        #expect(!WindowsPowerPresentation.isPending(online))
        #expect(WindowsPowerPresentation.pendingText(online) == nil)

        let pendingShutdown = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .shutdown, state: .pending, requestedAt: 1, deliveredAt: nil))
        #expect(WindowsPowerPresentation.isPending(pendingShutdown))
        #expect(WindowsPowerPresentation.pendingText(pendingShutdown) == "上一条关机请求还在等待 Windows 接收（最多 30 秒）。")

        let pendingReboot = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .reboot, state: .pending, requestedAt: 1, deliveredAt: nil))
        #expect(WindowsPowerPresentation.pendingText(pendingReboot) == "上一条重启请求还在等待 Windows 接收（最多 30 秒）。")

        let pendingSleep = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .sleep, state: .pending, requestedAt: 1, deliveredAt: nil))
        #expect(WindowsPowerPresentation.pendingText(pendingSleep) == "上一条睡眠请求还在等待 Windows 接收（最多 30 秒）。")

        let pendingMacosStart = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .macosStart, state: .pending, requestedAt: 1, deliveredAt: nil))
        #expect(WindowsPowerPresentation.pendingText(pendingMacosStart) == "上一条启动 macOS 的请求还在等待 Windows 接收（最多 30 秒）。")
        #expect(MacosPresentation.pendingText(pendingMacosStart) == "上一条启动 macOS 的请求还在等待 Windows 接收（最多 30 秒）。")

        let pendingMacosStop = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .macosStop, state: .pending, requestedAt: 1, deliveredAt: nil))
        #expect(WindowsPowerPresentation.pendingText(pendingMacosStop) == "上一条关机 macOS 的请求还在等待 Windows 接收（最多 30 秒）。")

        let delivered = makeWindowsStatus(
            command: WindowsPowerCommand(
                id: "id", action: .shutdown, state: .delivered, requestedAt: 1, deliveredAt: 2))
        #expect(!WindowsPowerPresentation.isPending(delivered))
        #expect(WindowsPowerPresentation.pendingText(delivered) == nil)
    }
}
