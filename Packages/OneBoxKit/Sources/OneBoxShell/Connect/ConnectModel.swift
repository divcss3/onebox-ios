import Foundation
import Observation
import OneBoxCore

/// ConnectMessages 是连接界面自己校验手填内容时说的话；敲门链接的话在 `KnockLinkError.message`，服务器的话在 `AuthMessages`。
enum ConnectMessages {
    static let serverRequired = "请先填写服务器地址"
    static let serverInvalid = "服务器地址不对：应当形如 https://你的域名（内网地址写成 http://IP:端口）"
    static let secretRequired = "请先填写口令"
    static let secretInvalid = "口令不对：口令是 \(GateSecret.length) 位的字母、数字、下划线或短横线"
}

/// ConnectModel 是连接界面的逻辑：粘贴「敲门链接」，或者手填服务器地址与口令，交给 `AuthStore` 去敲门。
/// 校验在这里做，格式不对的内容不会发出任何请求；敲门是否成功由状态机说了算，成功后阶段变了，界面自然换掉。
@MainActor
@Observable
final class ConnectModel {
    /// Mode 是两种填法：粘贴一条链接，或者分开手填。
    enum Mode: Sendable, Equatable {
        case link
        case manual
    }

    private(set) var mode: Mode = .link
    private(set) var link = ""
    private(set) var serverText = ""
    private(set) var secretText = ""
    private(set) var linkError: String?
    private(set) var serverError: String?
    private(set) var secretError: String?
    private(set) var isConnecting = false

    /// failure 是最近一次敲门失败时对用户说的话，重新输入就撤掉。
    private var failure: String?
    /// noticeDismissed 表示用户已经在改了：一进来就有的「口令不对或已更换」（口令在运行中被服务器拒绝）只在他动手之前显示。
    private var noticeDismissed = false

    private let auth: AuthStore

    init(auth: AuthStore) {
        self.auth = auth
    }

    /// notice 是输入框之外的提示：敲门失败的原因，或者一进连接界面就有的「口令不对或已更换」。
    var notice: String? {
        if let failure { return failure }
        if !noticeDismissed, case .needsKnock(.rejected) = auth.phase { return AuthMessages.knockRejected }
        return nil
    }

    // MARK: 输入

    func updateLink(_ text: String) {
        link = text
        linkError = nil
        editing()
    }

    func updateServer(_ text: String) {
        serverText = text
        serverError = nil
        editing()
    }

    func updateSecret(_ text: String) {
        secretText = text
        secretError = nil
        editing()
    }

    /// switchMode 在两种填法之间切换；两边各自填的内容都留着，错误提示不带过去。
    func switchMode() {
        mode = mode == .link ? .manual : .link
        linkError = nil
        serverError = nil
        secretError = nil
        editing()
    }

    private func editing() {
        failure = nil
        noticeDismissed = true
    }

    // MARK: 连接

    /// connect 校验输入并敲门。敲开了就清空输入（口令不该留在界面上），失败就留着输入、说明原因。
    func connect() async {
        guard !isConnecting else { return }
        editing()
        linkError = nil
        serverError = nil
        secretError = nil
        guard let target = validated() else { return }

        isConnecting = true
        let message = await auth.connect(to: target.address, secret: target.secret)
        isConnecting = false

        if let message {
            failure = message
            return
        }
        guard case .needsKnock(let reason) = auth.phase else {
            link = ""
            serverText = ""
            secretText = ""
            return
        }
        // 门敲开了，可状态机还停在要敲门：不是任务被取消，就是随后问「我是谁」时门禁又被拒绝。输入留着，被拒绝的话照样要说。
        noticeDismissed = reason != .rejected
    }

    private func validated() -> (address: ServerAddress, secret: GateSecret)? {
        switch mode {
        case .link:
            do {
                let parsed = try KnockLink.parse(link)
                return (parsed.server, parsed.secret)
            } catch {
                linkError = error.message
                return nil
            }
        case .manual:
            let address = ServerAddress(serverText)
            let secret = GateSecret(secretText.trimmingCharacters(in: .whitespacesAndNewlines))
            if address == nil {
                serverError = Self.isBlank(serverText) ? ConnectMessages.serverRequired : ConnectMessages.serverInvalid
            }
            if secret == nil {
                secretError = Self.isBlank(secretText) ? ConnectMessages.secretRequired : ConnectMessages.secretInvalid
            }
            guard let address, let secret else { return nil }
            return (address, secret)
        }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
