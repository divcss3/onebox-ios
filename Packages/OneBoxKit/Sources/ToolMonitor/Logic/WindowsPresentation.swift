import Foundation
import OneBoxCore

/// WindowsPresentation 把 Windows 主机的状态整理成页面与规格弹层上要写的字，逐条对应 Web 的 `WindowsMonitor.vue`。
public enum WindowsPresentation {
    /// hostname 是页面顶部写的机器名：还没收到上报时用主力机兜底。
    public static func hostname(_ status: WindowsStatus?) -> String {
        status?.snapshot?.host.hostname ?? status?.name ?? WindowsMessages.defaultName
    }

    /// pill 是状态胶囊里的一行：尚未连接、在线（主机名、在线时长与系统）或离线（上次上报多久以前）。
    public static func pill(_ status: WindowsStatus?) -> String {
        guard let status else { return "" }
        guard let snapshot = status.snapshot else {
            return WindowsMessages.notConnected(status.name)
        }
        let host = snapshot.host
        if status.online {
            return WindowsMessages.onlinePill(
                host: host.hostname, online: Format.duration(host.uptime), system: MonitorFormat.system(host))
        }
        return WindowsMessages.offlinePill(host: host.hostname, ago: MonitorFormat.ago(snapshot.age))
    }

    /// pillTone 是状态胶囊前面的圆点：在线绿色，收到过上报但离线是灰色，从没收到过是警告色。
    public static func pillTone(_ status: WindowsStatus?, everConnected: Bool) -> NoteTone {
        if status?.online == true, status?.snapshot != nil { return .ok }
        if everConnected { return .idle }
        return .warn
    }

    /// offlineNotice 是离线时顶上的提示；在线、从没上报过或还没有状态时没有话要说。
    public static func offlineNotice(_ status: WindowsStatus?) -> String? {
        guard let status, let snapshot = status.snapshot, !status.online else { return nil }
        return WindowsMessages.offlineNotice(ago: MonitorFormat.ago(snapshot.age))
    }

    /// channelNotice 是 Windows 上报端口没配好或没起来时的说明；在线时不打扰。
    public static func channelNotice(_ status: WindowsStatus?) -> String? {
        guard let status, !status.online else { return nil }
        let channel = status.channel
        if !channel.listenError.isEmpty {
            return WindowsMessages.channelListenError(channel.listenError)
        }
        if !channel.listening {
            return channel.keySet ? WindowsMessages.channelNotOpen : WindowsMessages.channelNotConfigured
        }
        return nil
    }

    /// staleNote 在 Windows 在线却超过十秒没有上报新数据时提醒：页面读到的还是最后一份。
    public static func staleNote(_ status: WindowsStatus?) -> String? {
        guard let status, status.online, let snapshot = status.snapshot, MonitorPresentation.isStale(snapshot) else {
            return nil
        }
        return WindowsMessages.staleNote(seconds: Int(snapshot.age))
    }

    /// specs 是「Windows 规格」弹层里的各行，按 Web 的顺序；从没上报过时为空。
    public static func specs(_ status: WindowsStatus?) -> [SpecRow] {
        guard let status, let snapshot = status.snapshot else { return [] }
        let host = snapshot.host
        let cpu = snapshot.cpu
        let memory = snapshot.memory
        let system = systemPartition(snapshot)
        return [
            SpecRow(id: "hostname", label: MonitorMessages.specHostname, value: host.hostname),
            SpecRow(id: "os", label: MonitorMessages.specOs, value: MonitorFormat.system(host)),
            SpecRow(
                id: "kernel", label: WindowsMessages.specSystemVersion,
                value: host.kernel.isEmpty ? Format.noFigure : host.kernel),
            SpecRow(
                id: "cpu", label: MonitorMessages.specCpu,
                value: MonitorMessages.cores(physical: cpu.physicalCores, logical: cpu.logicalCores)),
            SpecRow(
                id: "memory", label: MonitorMessages.specMemory,
                value: memory.swapTotal > 0
                    ? "\(Format.size(memory.total)) + \(Format.size(memory.swapTotal)) \(WindowsMessages.memorySwap)"
                    : Format.size(memory.total)),
            SpecRow(
                id: "mount", label: WindowsMessages.specSystemDisk,
                value: system.map {
                    "\($0.mount) · \(Format.size($0.total))（已用 \(Format.size($0.used))）"
                } ?? Format.noFigure),
            SpecRow(id: "uptime", label: MonitorMessages.specUptime, value: Format.duration(host.uptime)),
            SpecRow(
                id: "agent", label: WindowsMessages.specAgentVersion,
                value: status.agentVersion.isEmpty ? Format.noFigure : status.agentVersion),
        ]
    }

    /// systemPartition 是规格里看的系统盘：优先盘符（如 `C:`），没有就取第一个。
    private static func systemPartition(_ snapshot: Snapshot) -> Partition? {
        let partitions = snapshot.disk.partitions
        return partitions.first(where: isDriveLetter) ?? partitions.first
    }

    private static func isDriveLetter(_ partition: Partition) -> Bool {
        let mount = partition.mount
        let parts = Array(mount)
        guard parts.count == 2 || parts.count == 3 else { return false }
        guard let letter = parts.first, letter.isASCII, letter.isLetter else { return false }
        guard parts[1] == ":" else { return false }
        return parts.count == 2 || parts[2] == "\\" || parts[2] == "/"
    }
}

/// WindowsPowerPresentation 是 Windows 电源弹层、确认弹窗与发出后提示上的字，逐条对应 Web 的 `WindowsPowerButton.vue`。
public enum WindowsPowerPresentation {
    public static func label(_ action: WindowsPowerAction) -> String {
        switch action {
        case .wake: WindowsMessages.powerWake
        case .reboot: WindowsMessages.powerReboot
        case .shutdown: WindowsMessages.powerShutdown
        case .sleep: WindowsMessages.powerSleep
        }
    }

    public static func hint(_ action: WindowsPowerAction) -> String {
        switch action {
        case .wake: WindowsMessages.wakeHint
        case .reboot: WindowsMessages.rebootHint
        case .shutdown: WindowsMessages.shutdownHint
        case .sleep: WindowsMessages.sleepHint
        }
    }

    /// sent 是请求成功后弹出的提示：只说已经发给谁，不断言已经执行。
    public static func sent(_ action: WindowsPowerAction) -> String {
        switch action {
        case .wake: WindowsMessages.wakeSent
        case .reboot: WindowsMessages.rebootSent
        case .shutdown: WindowsMessages.shutdownSent
        case .sleep: WindowsMessages.sleepSent
        }
    }

    /// confirmAlertTitle 是 iOS 系统确认弹窗的标题（iOS 独有）。
    public static func confirmAlertTitle(_ action: WindowsPowerAction) -> String {
        switch action {
        case .wake: WindowsMessages.wakeConfirmTitle
        case .reboot: WindowsMessages.rebootConfirmTitle
        case .shutdown: WindowsMessages.shutdownConfirmTitle
        case .sleep: WindowsMessages.sleepConfirmTitle
        }
    }

    public static func description(status: WindowsStatus?, hostname: String) -> String {
        if status?.online == true {
            WindowsMessages.confirming(hostname)
        } else {
            WindowsMessages.offlineDescription(hostname)
        }
    }

    public static func hasMAC(_ status: WindowsStatus?) -> Bool {
        !(status?.mac ?? "").isEmpty
    }

    public static func isPending(_ status: WindowsStatus?) -> Bool {
        status?.command?.state == .pending
    }

    /// pendingText 说明上一条命令还在队列里等 Windows 接收；没有待领命令时是 nil。
    public static func pendingText(_ status: WindowsStatus?) -> String? {
        guard let command = status?.command, command.state == .pending else { return nil }
        switch command.action {
        case .shutdown: return WindowsMessages.pendingShutdown()
        case .reboot: return WindowsMessages.pendingReboot()
        case .sleep: return WindowsMessages.pendingSleep()
        case .macosStart: return WindowsMessages.pendingMacosStart()
        case .macosStop: return WindowsMessages.pendingMacosStop()
        }
    }
}
