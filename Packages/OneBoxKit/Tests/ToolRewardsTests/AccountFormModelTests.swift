import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolRewards

/// 添加与编辑账号的表单，逐条对应 Web 的 `AccountForm.test.ts`：校验、只送改过的密码类字段、失败写在表单里。
/// 时限是兜底：假接口会让请求挂起，万一哪条守卫坏了变成死等，一分钟后也要报失败而不是挂住整轮测试。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AccountFormModelTests {
    /// Saved 记下表单交给页面的结果。
    final class Saved {
        var results: [(account: Account, created: Bool)] = []
    }

    private func make(
        _ api: ScriptedRewardsAPI = ScriptedRewardsAPI(), account: Account? = nil, toasts: ToastCenter = ToastCenter(),
        saved: Saved = Saved()
    ) -> AccountFormModel {
        AccountFormModel(account: account, api: api, toasts: toasts) { account, created in
            saved.results.append((account, created))
        }
    }

    /// stored 是编辑用的账号：带一个用户名与端口都有的代理。
    private var stored: Account {
        sampleAccount(
            2, email: "bob@example.test", hasPassword: true, hasTotp: true, recoveryEmail: "rescue@example.test",
            geoLocale: "CN", langCode: "zh-CN", proxy: sampleProxy())
    }

    // MARK: 起始内容

    @Test("新增：邮箱空着，地区默认 auto、语言默认 en，没有代理，三个密码框是开着的")
    func addStartsBlank() {
        let form = make()
        #expect(!form.isEditing)
        #expect(form.title == "添加账号")
        #expect(form.email == "")
        #expect(form.geo == "auto")
        #expect(form.lang == "en")
        #expect(form.proxyURL == "")
        #expect(form.proxyPort == "")
        #expect(form.secrets == .none)
        #expect(!form.secretsShut)
        #expect(form.secretsPlaceholder == "")
        #expect(!form.advancedOpen)
    }

    @Test("编辑：照账号现状填，密码类三项读到之前是关着的，框里写着「正在读取…」")
    func editStartsFromTheAccount() {
        let form = make(account: stored)
        #expect(form.isEditing)
        #expect(form.title == "编辑账号")
        #expect(form.email == "bob@example.test")
        #expect(form.recovery == "rescue@example.test")
        #expect(form.geo == "CN")
        #expect(form.lang == "zh-CN")
        #expect(form.proxyURL == "http://127.0.0.1")
        #expect(form.proxyPort == "8080")
        #expect(form.proxyUser == "fixture-user")
        #expect(form.password == "" && form.totp == "" && form.proxyPassword == "")
        #expect(form.secrets == .loading)
        #expect(form.secretsShut)
        #expect(form.secretsPlaceholder == "正在读取…")
    }

    @Test("账号没有代理：端口框是空的，不是 0")
    func noProxyMeansAnEmptyPort() {
        let form = make(account: sampleAccount(2, proxy: nil))
        #expect(form.proxyURL == "")
        #expect(form.proxyPort == "")
    }

    // MARK: 读密码类内容

    @Test("读到后填进三个框并打开它们")
    func loadedSecretsFillTheFields() async {
        let api = ScriptedRewardsAPI()
        let form = make(api, account: stored)
        await form.loadSecrets()
        #expect(api.secretsReads == [2])
        #expect(form.password == "FixtureSecret_password")
        #expect(form.totp == "FIXTURETOTPSECRET")
        #expect(form.proxyPassword == "FixtureSecret_proxy")
        #expect(form.secrets == .ready)
        #expect(!form.secretsShut)
        #expect(form.secretsPlaceholder == "")
        #expect(form.secretsFailure == nil)
    }

    @Test("新增不读密码类内容")
    func addingNeverReadsSecrets() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        await form.loadSecrets()
        #expect(api.secretsReads.isEmpty)
        #expect(form.secrets == .none)
    }

    @Test("重复调用只读一次")
    func loadsOnlyOnce() async {
        let api = ScriptedRewardsAPI()
        let form = make(api, account: stored)
        await form.loadSecrets()
        await form.loadSecrets()
        #expect(api.secretsReads == [2])
    }

    @Test("读不到：三个框一直关着并写明原因，别的字段照样能改；原值留空，所以什么密码都不会送")
    func failedSecretsKeepTheBoxesShut() async {
        let api = ScriptedRewardsAPI()
        api.secretsResult = .failure(ApiError(status: 502, message: "连不上 Rewards 服务"))
        let form = make(api, account: stored)
        await form.loadSecrets()
        #expect(form.secrets == .failed("连不上 Rewards 服务"))
        #expect(form.secretsShut)
        #expect(
            form.secretsFailure
                == "无法读取已保存的密码、两步验证密钥和代理密码（连不上 Rewards 服务），这几项暂时不能修改；关掉表单再打开可以重试。")
        #expect(form.password == "" && form.totp == "" && form.proxyPassword == "")

        form.recovery = "other@example.test"
        #expect(await form.submit())
        let sent = api.updates[0].input
        #expect(sent.password == nil && sent.totpSecret == nil)
        #expect(sent.proxy?.password == nil)
        #expect(sent.recoveryEmail == "other@example.test")
    }

    @Test("读到一半表单被关掉（任务取消）：不算读失败，再出现时能重新读")
    func cancelledReadIsRetriedLater() async {
        let api = ScriptedRewardsAPI()
        api.holdSecrets.isOn = true
        let form = make(api, account: stored)
        let reading = Task { await form.loadSecrets() }
        #expect(await eventually { api.holdSecrets.count == 1 })
        reading.cancel()
        api.holdSecrets.release()
        await reading.value
        #expect(form.secrets == .loading, "取消不是失败，框仍然是「正在读取」")

        api.holdSecrets.isOn = false
        await form.loadSecrets()
        #expect(api.secretsReads == [2, 2])
        #expect(form.secrets == .ready)
    }

    // MARK: 校验

    @Test("邮箱必填：空的与只有空白的都不行，错误写在邮箱框下，什么都不发")
    func emailIsRequired() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        #expect(await form.submit() == false)
        #expect(form.emailError == "请填写邮箱")
        form.email = "   \n"
        #expect(await form.submit() == false)
        #expect(form.emailError == "请填写邮箱")
        #expect(api.created.isEmpty)
        #expect(form.failure == nil)

        form.email = "carol@example.test"
        #expect(await form.submit())
        #expect(form.emailError == nil, "再提交时旧的错误要清掉")
    }

    @Test(
        "代理地址填了，端口就必须是 1 到 65535 的整数：不合格时错误写在端口下，高级设置自动展开，什么都不发",
        arguments: ["", "0", "65536", "-1", "8080.5", "abc", "８０８０"])
    func proxyPortMustBeValid(port: String) async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        form.email = "carol@example.test"
        form.proxyURL = "http://127.0.0.1"
        form.proxyPort = port
        #expect(await form.submit() == false)
        #expect(form.portError == "端口应当是 1 到 65535 的整数")
        #expect(form.advancedOpen)
        #expect(api.created.isEmpty)
    }

    @Test("端口的两个边界 1 与 65535 都合格，前后的空白不算")
    func proxyPortBoundaries() async {
        for port in ["1", " 65535 "] {
            let api = ScriptedRewardsAPI()
            let form = make(api)
            form.email = "carol@example.test"
            form.proxyURL = "http://127.0.0.1"
            form.proxyPort = port
            #expect(await form.submit(), "端口 \(port)")
            #expect(form.portError == nil)
        }
    }

    @Test("代理地址留空表示不用代理：只送 {url: \"\"}，端口里的乱字也不管")
    func emptyProxyUrlClearsTheProxy() async {
        let api = ScriptedRewardsAPI()
        let form = make(api, account: stored)
        await form.loadSecrets()
        form.proxyURL = "  "
        form.proxyPort = "abc"
        #expect(await form.submit())
        #expect(api.updates[0].input.proxy == ProxyInput(url: ""))
        #expect(form.portError == nil)
    }

    // MARK: 请求体

    @Test("新增：文字去掉首尾空白再送；没填的密码不送")
    func createTrimsAndOmitsUntouchedSecrets() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        form.email = "  carol@example.test \n"
        form.recovery = " rescue@example.test "
        form.geo = " cn "
        form.lang = " zh-CN "
        #expect(await form.submit())
        #expect(
            api.created == [
                AccountInput(
                    email: "carol@example.test", recoveryEmail: "rescue@example.test", geoLocale: "cn",
                    langCode: "zh-CN", proxy: ProxyInput(url: ""))
            ])
    }

    @Test("新增：填了密码与两步验证密钥就送")
    func createSendsTypedSecrets() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        form.email = "carol@example.test"
        form.password = "FixtureSecret_new"
        form.totp = "FIXTURENEWTOTP"
        #expect(await form.submit())
        #expect(api.created[0].password == "FixtureSecret_new")
        #expect(api.created[0].totpSecret == "FIXTURENEWTOTP")
    }

    @Test("新增：带代理时送地址、整数端口与用户名，代理密码填了才送")
    func createWithAProxy() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        form.email = "carol@example.test"
        form.proxyURL = " socks5://proxy.example.test "
        form.proxyPort = "1080"
        form.proxyUser = " fixture-user "
        #expect(await form.submit())
        #expect(
            api.created[0].proxy
                == ProxyInput(url: "socks5://proxy.example.test", port: 1080, username: "fixture-user"))

        form.proxyPassword = "FixtureSecret_proxy"
        #expect(await form.submit())
        #expect(api.created[1].proxy?.password == "FixtureSecret_proxy")
    }

    @Test("编辑：什么密码都没动，请求体里就没有密码类字段，服务器保留原值")
    func editWithoutTouchingSecretsSendsNone() async {
        let api = ScriptedRewardsAPI()
        let form = make(api, account: stored)
        await form.loadSecrets()
        #expect(await form.submit())
        #expect(api.updates.count == 1)
        #expect(api.updates[0].index == 2)
        let sent = api.updates[0].input
        #expect(sent.password == nil)
        #expect(sent.totpSecret == nil)
        #expect(sent.proxy == ProxyInput(url: "http://127.0.0.1", port: 8080, username: "fixture-user"))
        #expect(sent.email == "bob@example.test")
        #expect(sent.geoLocale == "CN")
        #expect(sent.langCode == "zh-CN")
    }

    @Test("编辑：改了才送：改密码送新值，清空送空串，两步验证密钥与代理密码各自独立")
    func editSendsOnlyWhatChanged() async {
        let api = ScriptedRewardsAPI()
        let form = make(api, account: stored)
        await form.loadSecrets()
        form.password = "FixtureSecret_changed"
        form.totp = ""
        #expect(await form.submit())
        var sent = api.updates[0].input
        #expect(sent.password == "FixtureSecret_changed")
        #expect(sent.totpSecret == "", "清空要明确送空串，服务器据此清除")
        #expect(sent.proxy?.password == nil)

        form.password = "FixtureSecret_password"
        form.totp = "FIXTURETOTPSECRET"
        form.proxyPassword = ""
        #expect(await form.submit())
        sent = api.updates[1].input
        #expect(sent.password == nil, "改回原值等于没改")
        #expect(sent.totpSecret == nil)
        #expect(sent.proxy?.password == "")
    }

    // MARK: 提交的结果

    @Test("新增成功：提示、把存下的账号交给页面（标明是新增），返回 true")
    func createSucceeds() async {
        let api = ScriptedRewardsAPI()
        let toasts = ToastCenter()
        let saved = Saved()
        let form = make(api, toasts: toasts, saved: saved)
        form.email = "carol@example.test"
        #expect(await form.submit())
        #expect(toastMessages(toasts, .success) == ["已添加，点「应用变更」后生效"])
        #expect(saved.results.count == 1)
        #expect(saved.results[0].account == sampleAccount(3, email: "new@example.test"))
        #expect(saved.results[0].created)
        #expect(form.failure == nil)
        #expect(!form.isSaving)
    }

    @Test("编辑成功：走修改接口，提示不同，交给页面的标明不是新增")
    func updateSucceeds() async {
        let api = ScriptedRewardsAPI()
        let toasts = ToastCenter()
        let saved = Saved()
        let form = make(api, account: stored, toasts: toasts, saved: saved)
        await form.loadSecrets()
        #expect(await form.submit())
        #expect(api.created.isEmpty)
        #expect(toastMessages(toasts, .success) == ["已保存，点「应用变更」后生效"])
        #expect(saved.results.count == 1)
        #expect(saved.results[0].created == false)
    }

    @Test("服务器拒绝：原话写在表单里，不弹提示，不交给页面，填的内容原样留着；再提交成功后失败说明消失")
    func rejectionIsWrittenInTheForm() async {
        let api = ScriptedRewardsAPI()
        api.createResult = .failure(ApiError(status: 400, message: "邮箱格式不正确"))
        let toasts = ToastCenter()
        let saved = Saved()
        let form = make(api, toasts: toasts, saved: saved)
        form.email = "not-an-email"
        form.password = "FixtureSecret_keep"
        #expect(await form.submit() == false)
        #expect(form.failure == "邮箱格式不正确")
        #expect(form.email == "not-an-email")
        #expect(form.password == "FixtureSecret_keep")
        #expect(toasts.toasts.isEmpty)
        #expect(saved.results.isEmpty)
        #expect(!form.isSaving)

        api.createResult = .success(sampleAccount(3))
        form.email = "carol@example.test"
        #expect(await form.submit())
        #expect(form.failure == nil)
    }

    @Test("网络失败说网络的话；不是 ApiError 的失败用兜底文案")
    func networkFailureWords() async {
        let api = ScriptedRewardsAPI()
        api.createResult = .failure(networkDown)
        let form = make(api)
        form.email = "carol@example.test"
        #expect(await form.submit() == false)
        #expect(form.failure == "网络连接失败，请检查网络后重试")
    }

    @Test("被门禁挡下（请先登录）：认证流程会接手，表单里不写这句话")
    func aGateRefusalIsLeftToTheAuthFlow() async {
        let api = ScriptedRewardsAPI()
        api.createResult = .failure(ApiError(status: 401, message: "请先登录"))
        let form = make(api)
        form.email = "carol@example.test"
        #expect(await form.submit() == false)
        #expect(form.failure == nil)
    }

    @Test("请求被取消：不写失败，也不交给页面")
    func cancellationIsSilent() async {
        let api = ScriptedRewardsAPI()
        api.cancelsWrites = true
        let saved = Saved()
        let form = make(api, saved: saved)
        form.email = "carol@example.test"
        #expect(await form.submit() == false)
        #expect(form.failure == nil)
        #expect(saved.results.isEmpty)
        #expect(!form.isSaving)
    }

    // MARK: 请看这里

    @Test("出错时指给界面看：空邮箱指向邮箱框、端口不对指向端口框、服务器拒绝指向失败说明；一路顺利时不指")
    func errorsPointTheUserAtThePlace() async {
        let api = ScriptedRewardsAPI()
        let form = make(api)
        #expect(form.attention == nil)

        #expect(await form.submit() == false)
        #expect(form.attention?.place == .email)

        form.email = "carol@example.test"
        form.proxyURL = "http://127.0.0.1"
        form.proxyPort = "0"
        #expect(await form.submit() == false)
        #expect(form.attention?.place == .port)

        api.createResult = .failure(ApiError(status: 409, message: "这个邮箱已经添加过了"))
        form.proxyURL = ""
        #expect(await form.submit() == false)
        #expect(form.attention?.place == .failure)

        api.createResult = .success(sampleAccount(3))
        let before = form.attention
        #expect(await form.submit())
        #expect(form.attention == before, "成功了不再指")
    }

    @Test("同一个错误连着出现两次，是两个不同的信号：界面才会再滚一次")
    func theSameErrorTwiceIsTwoSignals() async {
        let form = make()
        #expect(await form.submit() == false)
        let first = form.attention
        #expect(await form.submit() == false)
        #expect(form.attention?.place == first?.place)
        #expect(form.attention != first)
    }

    @Test("被门禁挡下或被取消不指：这时表单里没有新的话")
    func silentFailuresPointNowhere() async {
        let api = ScriptedRewardsAPI()
        api.createResult = .failure(ApiError(status: 401, message: "请先登录"))
        let form = make(api)
        form.email = "carol@example.test"
        #expect(await form.submit() == false)
        #expect(form.attention == nil)

        api.cancelsWrites = true
        #expect(await form.submit() == false)
        #expect(form.attention == nil)
    }

    @Test("保存期间再点保存：只发一个请求")
    func doubleSubmitSendsOne() async {
        let api = ScriptedRewardsAPI()
        api.holdCreate.isOn = true
        let form = make(api)
        form.email = "carol@example.test"
        let first = Task { await form.submit() }
        #expect(await eventually { api.holdCreate.count == 1 })
        #expect(form.isSaving)
        #expect(await form.submit() == false)
        api.holdCreate.release()
        #expect(await first.value)
        #expect(api.created.count == 1)
        #expect(!form.isSaving)
    }
}
