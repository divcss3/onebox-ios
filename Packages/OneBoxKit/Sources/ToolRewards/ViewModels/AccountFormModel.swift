import Foundation
import Observation
import OneBoxCore
import OneBoxDesign

/// AccountFormModel 是「添加账号」与「编辑账号」表单背后的状态，规则逐条对应 Web 的 `AccountForm.vue`。
/// 失败写在表单里，用户填的内容原样留着，改一改就能再提交；成功之后经 `onSaved` 交给页面去更新账号列表。
@MainActor @Observable
public final class AccountFormModel: Identifiable {
    /// SecretsState 是编辑时三项密码类内容的读取状态。总览里没有它们（只有「有没有」），要单独读一次：
    /// 读到之前和读不到时对应的输入框是关着的，所以什么密码都不会送出，服务器保留原值，空框也不会被当成「清除」。
    public enum SecretsState: Sendable, Equatable {
        case none
        case loading
        case ready
        case failed(String)
    }

    /// Place 是表单里出错时要让人看到的地方。
    enum Place: Hashable, Sendable { case email, port, failure }

    /// 与 `Identifiable` 配合，让 `.sheet(item:)` 每次新开表单都是一个新的弹层。
    public nonisolated let id = UUID()

    /// account 有值是修改这个账号，没有是新增。
    public let account: Account?

    public var email: String
    public var password = ""
    public var totp = ""
    public var recovery: String
    public var geo: String
    public var lang: String
    public var proxyURL: String
    public var proxyPort: String
    public var proxyUser: String
    public var proxyPassword = ""
    /// advancedOpen 是「高级设置」展开了没有。端口填错时要自动展开，不然错误写在看不见的地方。
    public var advancedOpen = false

    public private(set) var secrets: SecretsState
    public private(set) var emailError: String?
    public private(set) var portError: String?
    public private(set) var failure: String?
    public private(set) var isSaving = false
    /// attention 在每次出错时换成新值，界面据此滚到出错的地方，见 `Beacon`。
    private(set) var attention: Beacon<Place>?

    private let api: any RewardsAPI
    private let toasts: ToastCenter
    private let onSaved: @MainActor (Account, Bool) -> Void
    /// loaded 是读到的密码类原值：提交时只送和它不一样的。没读到时它是空值，与关着的空输入框一致。
    private var loaded = AccountSecrets(password: "", totpSecret: "", proxyPassword: "")
    private var loadStarted = false
    private var beacons = 0

    public init(
        account: Account?, api: any RewardsAPI, toasts: ToastCenter,
        onSaved: @escaping @MainActor (_ saved: Account, _ created: Bool) -> Void
    ) {
        self.account = account
        self.api = api
        self.toasts = toasts
        self.onSaved = onSaved
        email = account?.email ?? ""
        recovery = account?.recoveryEmail ?? ""
        geo = account?.geoLocale ?? "auto"
        lang = account?.langCode ?? "en"
        proxyURL = account?.proxy?.url ?? ""
        proxyPort = account?.proxy.map { String($0.port) } ?? ""
        proxyUser = account?.proxy?.username ?? ""
        secrets = account == nil ? .none : .loading
    }

    public var isEditing: Bool { account != nil }

    public var title: String { isEditing ? RewardsMessages.editAccount : RewardsMessages.addAccount }

    /// secretsShut 为真时三个密码类输入框是关着的。
    public var secretsShut: Bool {
        switch secrets {
        case .loading, .failed: true
        case .none, .ready: false
        }
    }

    /// secretsPlaceholder 在读取期间告诉用户为什么框是空的。
    public var secretsPlaceholder: String {
        secrets == .loading ? RewardsMessages.reading : ""
    }

    /// secretsFailure 是读不到时写在表单顶上的那句话。
    public var secretsFailure: String? {
        if case .failed(let reason) = secrets { RewardsMessages.secretsFailure(reason) } else { nil }
    }

    /// loadSecrets 读一次密码类内容，读到后填进输入框；表单出现时调用，重复调用只读一次。
    /// 读不到不拦着其他字段：邮箱、地区这些照样能改，只是密码类三项暂时不能动。
    public func loadSecrets() async {
        guard let account, !loadStarted else { return }
        loadStarted = true
        let read: AccountSecrets
        do {
            read = try await api.accountSecrets(index: account.index)
        } catch is CancellationError {
            // 弹层中途被关掉：没读完，下次出现再读。
            loadStarted = false
            return
        } catch {
            secrets = .failed(describeError(error))
            return
        }
        loaded = read
        password = read.password
        totp = read.totpSecret
        proxyPassword = read.proxyPassword
        secrets = .ready
    }

    /// buildInput 校验并拼出请求体；不合格时把错误写到对应的输入框并返回 nil。
    /// 只送改过的密码类字段：没动就不送，服务器保留原值；清空了就送空串，服务器据此清除。
    func buildInput() -> AccountInput? {
        emailError = nil
        portError = nil

        let trimmedEmail = email.trimmed
        guard !trimmedEmail.isEmpty else {
            emailError = RewardsMessages.emailRequired
            point(at: .email)
            return nil
        }
        var input = AccountInput(
            email: trimmedEmail, recoveryEmail: recovery.trimmed, geoLocale: geo.trimmed, langCode: lang.trimmed)
        if password != loaded.password { input.password = password }
        if totp != loaded.totpSecret { input.totpSecret = totp }

        let url = proxyURL.trimmed
        guard !url.isEmpty else {
            // 地址留空表示不用代理；服务器会连同端口、用户名一起去掉。
            input.proxy = ProxyInput(url: "")
            return input
        }
        guard let port = Int(proxyPort.trimmed), (1...65535).contains(port) else {
            portError = RewardsMessages.portInvalid
            advancedOpen = true
            point(at: .port)
            return nil
        }
        var proxy = ProxyInput(url: url, port: port, username: proxyUser.trimmed)
        if proxyPassword != loaded.proxyPassword { proxy.password = proxyPassword }
        input.proxy = proxy
        return input
    }

    /// submit 保存，成功返回 true（调用方据此关掉表单）。同一刻只发一个请求；
    /// 失败写在表单里；门禁挡下与取消不弹也不写，外壳会去处理门禁。
    @discardableResult
    public func submit() async -> Bool {
        guard !isSaving else { return false }
        guard let input = buildInput() else { return false }
        failure = nil
        isSaving = true
        defer { isSaving = false }
        let saved: Account
        do {
            if let account {
                saved = try await api.updateAccount(index: account.index, input)
            } else {
                saved = try await api.createAccount(input)
            }
        } catch is CancellationError {
            return false
        } catch  where isGateRefusal(error) {
            return false
        } catch {
            failure = describeError(error)
            point(at: .failure)
            return false
        }
        let created = account == nil
        toasts.success(created ? RewardsMessages.accountAdded : RewardsMessages.accountSaved)
        onSaved(saved, created)
        return true
    }
}

extension AccountFormModel {
    private func point(at place: Place) {
        beacons += 1
        attention = Beacon(place: place, serial: beacons)
    }
}

extension String {
    /// trimmed 去掉首尾的空白与换行，与 Web 的 `trim()` 一致。
    fileprivate var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
