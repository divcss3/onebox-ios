import OneBoxCore
import OneBoxDesign
import SwiftUI

/// SetupCardView 是「完成这几步，备份就会自动开始」：三步清单，没配齐时才出现；在等授权码时清单下面多一个放授权码的分组。
/// 客户端与口令在「系统管理」里配，这里只说缺什么、去哪配（iOS 的工具之间不互相跳转）。
struct SetupCardView: View {
    let setup: BackupSetup
    let authorization: DeviceAuthorization?
    let busy: BackupViewModel.Action?
    let onConnect: () -> Void
    let onCopyCode: (String) -> Void

    @Environment(\.openURL) private var openURL

    private var pending: DeviceAuthorization? { authorization?.isPending == true ? authorization : nil }
    private var failure: String? { authorization?.failureMessage }
    /// offersConnect 说明现在该给「连接 Google Drive」：没连上、也没有授权码在等。
    private var offersConnect: Bool { pending == nil && !setup.authorized }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            steps
            if let pending {
                pendingSection(pending)
            }
        }
    }

    // MARK: 三步

    private var steps: some View {
        GroupedSection(BackupMessages.setupTitle) {
            clientStep
            passphraseStep
            authorizationStep
            if offersConnect {
                GroupedButtonRow(
                    setup.authInvalid || failure != nil ? BackupMessages.reconnect : BackupMessages.connect,
                    systemImage: "link.badge.plus", isLoading: busy == .connect, action: onConnect
                )
                .disabled(!setup.client || busy != nil)
                .accessibilityIdentifier("backup.connect")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.setupCard")
    }

    private var clientStep: some View {
        StepRow(id: "client", title: BackupMessages.clientTitle, done: setup.client) {
            StepNote(setup.client ? BackupMessages.clientDone : BackupMessages.clientMissing)
        }
    }

    private var passphraseStep: some View {
        let done = setup.passphrase == "ok"
        let note =
            done
            ? BackupMessages.passphraseDone
            : (setup.passphrase == "short" ? BackupMessages.passphraseShort : BackupMessages.passphraseMissing)
        return StepRow(id: "passphrase", title: BackupMessages.passphraseTitle, done: done) {
            StepNote(note)
        }
    }

    private var authorizationStep: some View {
        StepRow(id: "authorization", title: BackupMessages.authorizationTitle, done: setup.authorized) {
            if setup.authorized {
                StepNote(BackupMessages.authorizationDone)
            } else if setup.authInvalid {
                StepNote(BackupMessages.authorizationInvalid, color: .danger)
                    .accessibilityIdentifier("backup.authInvalid")
            } else if !setup.client {
                StepNote(BackupMessages.authorizationNeedsClient)
            } else if pending == nil {
                StepNote(BackupMessages.authorizationIntro)
            }
            if offersConnect, let failure {
                StepNote(failure, color: .danger)
                    .accessibilityIdentifier("backup.authError")
            }
        }
    }

    // MARK: 设备码

    private func pendingSection(_ pending: DeviceAuthorization) -> some View {
        let code = pending.userCode ?? ""
        let url = BackupFormat.safeHTTPSURL(pending.verificationURL)
        return GroupedSection(BackupMessages.pendingIntro) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                // 授权码要一眼读完、对着另一台设备敲：宁可缩小字号也不换行，拦腰折断的码没法抄。
                Text(code)
                    .font(.largeTitle.monospaced().weight(.semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .textSelection(.enabled)
                    .accessibilityLabel("授权码")
                    .accessibilityValue(code)
                    .accessibilityIdentifier("backup.userCode")
                if let url {
                    Text(url.absoluteString)
                        .font(Typography.rowDetail)
                        .foregroundStyle(.ink)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("backup.verificationURL")
                }
                if let expires = pending.expiresAt {
                    StepNote(BackupMessages.expiresNote(Format.dateTime(expires)))
                }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let url {
                GroupedButtonRow(BackupMessages.openVerification, systemImage: "safari") { openURL(url) }
                    .accessibilityIdentifier("backup.openVerification")
            }
            GroupedButtonRow(BackupMessages.copyCode, systemImage: "doc.on.doc") { onCopyCode(code) }
                .disabled(code.isEmpty)
                .accessibilityIdentifier("backup.copyCode")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.pending")
    }
}

/// StepRow 是清单里的一步：完成了是实心的对勾，没完成是空心圆（朗读时补上「已完成 / 未完成」，不能只靠图标与颜色）。
/// 无障碍字号下图标挪到文字上面：图标占着左边，说明文字只剩窄窄一列，一行放不下几个字。
private struct StepRow<Content: View>: View {
    let id: String
    let title: String
    let done: Bool
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))
        layout {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(done ? Color.success : Color.inkMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.rowTitle.weight(.medium))
                    .foregroundStyle(.ink)
                    .accessibilityLabel("\(title)，\(done ? BackupMessages.stepDone : BackupMessages.stepTodo)")
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("backup.step.\(id)")
    }
}

/// StepNote 是一步下面的说明文字。
private struct StepNote: View {
    let text: String
    let color: Color

    init(_ text: String, color: Color = .inkSoft) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(Typography.rowDetail)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
