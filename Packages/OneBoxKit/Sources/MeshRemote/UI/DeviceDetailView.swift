import SwiftUI

struct DeviceDetailView: View {
    let connection: MeshServerConnection
    let nodeId: String

    @State private var actionFeedback: String?
    @State private var actionFailed = false

    /// Live node state — updates as events arrive.
    private var node: MeshNode? { connection.nodes[nodeId] }

    var body: some View {
        Group {
            if let node {
                content(node)
            } else {
                ContentUnavailableView("设备已移除", systemImage: "questionmark.circle")
            }
        }
        .navigationTitle(node?.name ?? "设备")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ node: MeshNode) -> some View {
        let isLocal = connection.isLocalDevice(node)
        List {
            Section {
                headerCard(node)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section("远程控制") {
                // Remote desktop and files need an agent on the device. Relay
                // (agentless) devices can only do SSH, so those rows are hidden
                // for them rather than shown permanently disabled.
                if !isLocal {
                    NavigationLink {
                        DesktopView(connection: connection, node: node)
                    } label: {
                        ActionRow(icon: "ActionDesktop", title: "远程桌面",
                                  subtitle: "查看并控制屏幕")
                    }
                    .disabled(!node.hasAgent)
                }

                // Agent terminal — a shell run by the agent (works on Windows
                // without SSH). Only for agent devices that advertise the capability.
                if !isLocal && node.supportsTerminal {
                    NavigationLink {
                        AgentTerminalView(connection: connection, node: node)
                    } label: {
                        ActionRow(icon: "ActionTerminal", title: "终端",
                                  subtitle: "通过代理运行命令终端")
                    }
                    .disabled(!node.hasAgent)
                }

                NavigationLink {
                    SSHView(connection: connection, node: node)
                } label: {
                    ActionRow(icon: "ActionSSH", title: "SSH",
                              subtitle: "通过 SSH 连接终端（端口 \(node.sshPort ?? 22)）")
                }
                .disabled(!node.isOnline && !isLocal)

                if !isLocal {
                    NavigationLink {
                        FilesView(connection: connection, node: node)
                    } label: {
                        ActionRow(icon: "ActionFiles", title: "文件",
                                  subtitle: "浏览、上传和下载")
                    }
                    .disabled(!node.hasAgent)
                }
            }

            // Power actions require an agent: the server routes reboot/sleep/off
            // to the connected agent, and Wake-on-LAN needs MAC addresses only an
            // agent reports. Relay (agentless) devices support none of it, so the
            // whole section is hidden for them.
            if !isLocal {
                Section("电源") {
                    PowerActionButton(icon: "ActionWake", title: "唤醒", subtitle: "发送 Wake-on-LAN 唤醒包",
                                      requiresConfirm: false) {
                        await run("已发送 Wake-on-LAN 唤醒包。") {
                            try await connection.wake(nodeId: node.id)
                        }
                    }

                    PowerActionButton(icon: "ActionRestart", title: "重启",
                                      confirmTitle: "重启 \(node.name)？", confirmLabel: "重启") {
                        await run("已向 \(node.name) 发送重启命令。") {
                            try await connection.powerAction(nodeId: node.id, action: .reboot)
                        }
                    }
                    .disabled(!node.hasAgent)

                    PowerActionButton(icon: "ActionSleep", title: "睡眠",
                                      confirmTitle: "让 \(node.name) 进入睡眠？", confirmLabel: "睡眠") {
                        await run("已向 \(node.name) 发送睡眠命令。") {
                            try await connection.powerAction(nodeId: node.id, action: .sleep)
                        }
                    }
                    .disabled(!node.hasAgent)

                    PowerActionButton(icon: "ActionPower", title: "关机", destructive: true,
                                      confirmTitle: "关闭 \(node.name)？", confirmLabel: "关机") {
                        await run("已向 \(node.name) 发送关机命令。") {
                            try await connection.powerAction(nodeId: node.id, action: .powerOff)
                        }
                    }
                    .disabled(!node.hasAgent)
                }
            }

            detailsSection(node)
        }
        .listStyle(.insetGrouped)
        .alert(actionFailed ? "命令失败" : "完成", isPresented: Binding(
            get: { actionFeedback != nil },
            set: { if !$0 { actionFeedback = nil } }
        )) {
            Button("确定") { actionFeedback = nil }
        } message: {
            Text(actionFeedback ?? "")
        }
    }

    /// Runs a power/wake command, reporting the real outcome — the old code used
    /// `try?` and always claimed success even when the send failed.
    private func run(_ successMessage: String, _ command: @escaping () async throws -> Void) async {
        do {
            try await command()
            actionFailed = false
            actionFeedback = successMessage
        } catch {
            actionFailed = true
            actionFeedback = "无法发送命令——连接可能已断开。请下拉刷新设备列表后重试。"
        }
    }

    private func headerCard(_ node: MeshNode) -> some View {
        let isLocal = connection.isLocalDevice(node)
        let statusText = node.isOnline ? "在线" : (isLocal ? "经中继" : "离线")
        let statusColor: Color = node.isOnline ? .green : (isLocal ? .teal : .secondary)
        return VStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                DeviceGlyph(node: node, isLocal: isLocal, reachable: node.isOnline || isLocal, size: 50)
                    .frame(width: 84, height: 84)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                Circle()
                    .fill(node.isOnline ? Color.green : (isLocal ? Color.teal : Color(.systemGray4)))
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color(.systemGroupedBackground), lineWidth: 3))
                    .offset(x: 4, y: 4)
            }

            Text(node.name)
                .font(.title3.weight(.semibold))

            Text(statusText)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(statusColor.opacity(0.15), in: Capsule())
                .foregroundStyle(statusColor)

            if let os = node.osDescription, !os.isEmpty {
                Text(os)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func detailsSection(_ node: MeshNode) -> some View {
        Section("详情") {
            if let group = connection.meshes.first(where: { $0.id == node.meshId }) {
                DetailRow(label: "分组", value: group.name)
            }
            let host = node.host?.trimmingCharacters(in: .whitespaces) ?? ""
            let ip = node.ip?.trimmingCharacters(in: .whitespaces) ?? ""
            if !host.isEmpty {
                DetailRow(label: "地址", value: host)
            }
            // Only show IP separately when it adds information beyond the address.
            if !ip.isEmpty, ip != host {
                DetailRow(label: "IP 地址", value: ip)
            }
            if !node.users.isEmpty {
                DetailRow(label: "已登录用户", value: node.users.joined(separator: ", "))
            }
            if let desc = node.desc, !desc.isEmpty {
                DetailRow(label: "备注", value: desc)
            }
            if !node.tags.isEmpty {
                DetailRow(label: "标签", value: node.tags.joined(separator: ", "))
            }
        }
    }
}

/// A power button that confirms with a popover anchored to the button itself,
/// so the bubble points at the tapped row. Wake skips the confirmation.
struct PowerActionButton: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var destructive: Bool = false
    var requiresConfirm: Bool = true
    var confirmTitle: String = ""
    var confirmLabel: String = ""
    let action: () async -> Void

    @State private var showConfirm = false

    var body: some View {
        Button(role: destructive ? .destructive : nil) {
            if requiresConfirm {
                showConfirm = true
            } else {
                Task { await action() }
            }
        } label: {
            ActionRow(icon: icon, title: title, subtitle: subtitle,
                      tint: destructive ? .red : .accentColor)
        }
        .popover(isPresented: $showConfirm) {
            VStack(spacing: 16) {
                Text(confirmTitle)
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.center)
                Button(confirmLabel, role: destructive ? .destructive : nil) {
                    showConfirm = false
                    Task { await action() }
                }
                .buttonStyle(.borderedProminent)
                .tint(destructive ? .red : .accentColor)
                Button("取消") { showConfirm = false }
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .frame(minWidth: 240)
            .presentationCompactAdaptation(.popover)
        }
    }
}

struct ActionRow: View {
    /// Name of a custom template image asset in the catalog.
    let icon: String
    let title: String
    let subtitle: String?
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 12) {
            Image(icon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .padding(5)
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .foregroundStyle(tint == .red ? Color.red : Color.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.subheadline)
    }
}
