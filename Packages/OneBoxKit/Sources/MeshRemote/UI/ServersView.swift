import SwiftUI

/// Landing screen: saved servers and the add/edit flow.
struct ServersView: View {
    @Environment(AppState.self) private var app

    @State private var editingProfile: ServerProfile?
    @State private var showAddSheet = false
    @State private var connectingProfile: ServerProfile?
    @State private var connectError: String?
    @State private var passwordPrompt: ServerProfile?
    @State private var promptedPassword = ""
    @State private var ssoProfile: ServerProfile?   // presenting the SSO web login (re-auth)
    @State private var showAbout = false
    @State private var showOnboarding = false
    /// First-run walkthrough shows once. Existing users (who already have a
    /// profile saved) never see it.
    @AppStorage("meshremote.hasSeenOnboarding") private var hasSeenOnboarding = false

    var body: some View {
        Group {
            if app.profiles.isEmpty {
                emptyState
            } else {
                serverList
            }
        }
            .navigationTitle("MeshRemote")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showAbout = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingView { hasSeenOnboarding = true }
            }
            .sheet(isPresented: $showAddSheet) {
                ServerFormView { profile, password in
                    app.profiles.append(profile)
                    if profile.autoConnect { app.setAutoConnect(true, for: profile) }
                    app.saveProfiles()
                    if profile.authMethod == .password {
                        profile.password = password.isEmpty ? nil : password
                    }
                }
            }
            .sheet(item: $editingProfile) { profile in
                ServerFormView(existing: profile) { updated, password in
                    if let index = app.profiles.firstIndex(where: { $0.id == updated.id }) {
                        app.profiles[index] = updated
                    }
                    if updated.autoConnect { app.setAutoConnect(true, for: updated) }
                    app.saveProfiles()
                    if updated.authMethod == .password {
                        updated.password = password.isEmpty ? nil : password
                    }
                }
            }
            .sheet(item: $ssoProfile) { profile in
                SSOLoginView(profile: profile) { cookie in
                    profile.sessionCookie = cookie
                    connectSSO(profile, cookie: cookie)
                }
            }
            .task {
                if !hasSeenOnboarding && app.profiles.isEmpty { showOnboarding = true }
                autoConnectIfWanted()
            }
            .alert("连接失败", isPresented: Binding(
                get: { connectError != nil },
                set: { if !$0 { connectError = nil } }
            )) {
                Button("确定") { connectError = nil }
            } message: {
                Text(connectError ?? "")
            }
            .alert("\(passwordPrompt?.username ?? "") 的密码", isPresented: Binding(
                get: { passwordPrompt != nil },
                set: { if !$0 { passwordPrompt = nil } }
            )) {
                TextField("密码", text: $promptedPassword)
                Button("连接") {
                    if let profile = passwordPrompt {
                        connect(profile, password: promptedPassword)
                    }
                    promptedPassword = ""
                    passwordPrompt = nil
                }
                Button("取消", role: .cancel) {
                    promptedPassword = ""
                    passwordPrompt = nil
                }
            }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("暂无服务器")
            } icon: {
                Image("ServerGlyph")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
            }
        } description: {
            Text("添加你的 MeshCentral 服务器以开始使用。")
        } actions: {
            Button {
                showAddSheet = true
            } label: {
                Text("添加服务器")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("查看设置指南") { showOnboarding = true }
                .font(.subheadline)
                .padding(.top, 2)
        }
    }

    private var serverList: some View {
        List {
            ForEach(app.profiles) { profile in
                Button {
                    startConnect(profile)
                } label: {
                    HStack(spacing: 14) {
                        Image("ServerGlyph")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(profile.displayName.isEmpty ? profile.host : profile.displayName)
                                    .font(.headline)
                                    .foregroundStyle(Color.primary)
                                if profile.autoConnect {
                                    Image(systemName: "bolt.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            Text(subtitle(for: profile))
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        if connectingProfile?.id == profile.id {
                            ProgressView()
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .disabled(connectingProfile != nil)
                .swipeActions(edge: .trailing) {
                    Button("删除", systemImage: "trash", role: .destructive) {
                        ProfileStore.delete(profile)
                        app.profiles.removeAll { $0.id == profile.id }
                    }
                    Button("编辑", systemImage: "pencil") {
                        editingProfile = profile
                    }
                    .tint(.orange)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func subtitle(for profile: ServerProfile) -> String {
        switch profile.authMethod {
        case .password:
            return "\(profile.username) · \(profile.host)"
        case .sso:
            return "单点登录 · \(profile.host)"
        case .token:
            return "登录令牌 · \(profile.host)"
        }
    }

    // MARK: - Connect dispatch

    private func startConnect(_ profile: ServerProfile) {
        switch profile.authMethod {
        case .password:
            if let token = profile.loginToken {
                connectToken(profile, token: token)   // "stay signed in" — skips password & 2FA
            } else if let password = profile.password, !password.isEmpty {
                connect(profile, password: password)
            } else {
                passwordPrompt = profile
            }
        case .sso:
            if let token = profile.loginToken {
                connectToken(profile, token: token)
            } else if let cookie = profile.sessionCookie, !cookie.isEmpty {
                connectSSO(profile, cookie: cookie)
            } else {
                ssoProfile = profile   // never signed in / no stored session
            }
        case .token:
            if let token = profile.loginToken {
                connectToken(profile, token: token)
            } else {
                editingProfile = profile   // no token stored yet — go paste one
            }
        }
    }

    /// Once per launch: if a server is marked auto-connect and has stored
    /// credentials (password or SSO session), sign in without a tap.
    private func autoConnectIfWanted() {
        guard !app.hasAttemptedAutoConnect else { return }
        app.hasAttemptedAutoConnect = true
        guard app.connection == nil,
              let profile = app.profiles.first(where: \.autoConnect) else { return }
        switch profile.authMethod {
        case .password:
            if let token = profile.loginToken {
                connectToken(profile, token: token)
            } else if let password = profile.password, !password.isEmpty {
                connect(profile, password: password)
            }
        case .sso:
            if let token = profile.loginToken {
                connectToken(profile, token: token)
            } else if let cookie = profile.sessionCookie, !cookie.isEmpty {
                connectSSO(profile, cookie: cookie)
            }
        case .token:
            if let token = profile.loginToken {
                connectToken(profile, token: token)
            }
        }
    }

    private func connect(_ profile: ServerProfile, password: String) {
        connectingProfile = profile
        let connection = MeshServerConnection(profile: profile)
        Task {
            defer { connectingProfile = nil }
            do {
                try await connection.connect(password: password)
                // "Stay signed in": mint a durable login token so neither the
                // password nor a 2FA code is needed on future connects.
                if profile.staySignedIn, profile.loginToken == nil,
                   let token = await connection.createLoginToken() {
                    profile.loginToken = token
                }
                app.connection = connection
            } catch MeshError.twoFactorRequired {
                connectError = "此账户需要双重验证码。请编辑服务器并输入当前验证码后再连接。"
                editingProfile = profile
            } catch {
                // The server's own rejection message (bad password, account
                // locked) beats anything we can infer; fall back to advice
                // when the failure happened before the server ever answered.
                connectError = connection.failureMessage(for: error)
            }
        }
    }

    private func connectSSO(_ profile: ServerProfile, cookie: String) {
        connectingProfile = profile
        let connection = MeshServerConnection(profile: profile)
        Task {
            defer { connectingProfile = nil }
            do {
                try await connection.connect(sessionCookie: cookie)
                // Upgrade the short-lived session into a durable login token so
                // we won't need to sign in again. Falls back to the cookie if the
                // server has login tokens disabled.
                if let token = await connection.createLoginToken() {
                    profile.loginToken = token
                    profile.sessionCookie = nil
                }
                app.connection = connection
            } catch MeshError.credentialsRejected {
                // The saved session expired — clear it and prompt a fresh sign-in.
                profile.sessionCookie = nil
                ssoProfile = profile
            } catch {
                // Offline, server restarting, VPN not up: says nothing about the
                // cookie, and the sign-in page wouldn't load either. Keep it.
                connectError = connection.failureMessage(for: error)
            }
        }
    }

    private func connectToken(_ profile: ServerProfile, token: (user: String, pass: String)) {
        connectingProfile = profile
        let connection = MeshServerConnection(profile: profile)
        Task {
            defer { connectingProfile = nil }
            do {
                try await connection.connect(tokenUser: token.user, tokenPass: token.pass)
                app.connection = connection
            } catch MeshError.credentialsRejected {
                // The server refused the token (revoked or expired) — only now is it
                // safe to forget it and fall back to a fresh sign-in.
                profile.loginToken = nil
                switch profile.authMethod {
                case .sso:
                    ssoProfile = profile
                case .password:
                    if let password = profile.password, !password.isEmpty {
                        connect(profile, password: password)
                    } else {
                        passwordPrompt = profile
                    }
                case .token:
                    // A hand-entered token is the only credential here, so there's
                    // nothing to fall back to — send them to paste a fresh one.
                    connectError = "此登录令牌已失效。请在 MeshCentral 中创建新的令牌并在此输入。"
                    editingProfile = profile
                }
            } catch {
                // Offline, server restarting, VPN not up, IP ban: none of that means
                // the token is bad, and a hand-made one can't be re-minted from here.
                // Keep it and just report the failure.
                connectError = connection.failureMessage(for: error)
            }
        }
    }
}

/// Add / edit server form.
struct ServerFormView: View {
    var existing: ServerProfile?
    let onSave: (ServerProfile, String) -> Void

    @State private var displayName = ""
    @State private var host = ""
    @State private var username = ""
    @State private var password = ""
    @State private var twoFactorCode = ""
    @State private var allowSelfSigned = false
    @State private var savePassword = true
    @State private var autoConnect = false
    @State private var authMethod: AuthMethod = .password
    @State private var urlKey = ""
    @State private var staySignedIn = false
    @State private var connecting = false
    @State private var connectError: String?
    @State private var pendingSSOProfile: ServerProfile?
    @State private var tokenUser = ""
    @State private var tokenPass = ""
    @FocusState private var hostFieldFocused: Bool

    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称（可选）", text: $displayName)
                    TextField("host.example.com[:端口]", text: $host)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                        .focused($hostFieldFocused)
                        .onChange(of: hostFieldFocused) { _, focused in
                            if !focused { normalizeHostField() }
                        }
                    TextField("登录密钥（可选）", text: $urlKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("服务器")
                } footer: {
                    Text("你可以直接粘贴完整的服务器 URL——MeshRemote 会保留地址并提取登录密钥。如果使用非默认的 MeshCentral 域，请包含其路径（host.example.com/domain1）。登录密钥是部分服务器在 URL 中要求的 ?key= 值；如果你的服务器不使用，请留空。")
                }

                Section {
                    Picker("登录方式", selection: $authMethod) {
                        Text("密码").tag(AuthMethod.password)
                        Text("单点登录").tag(AuthMethod.sso)
                        Text("登录令牌").tag(AuthMethod.token)
                    }
                } footer: {
                    switch authMethod {
                    case .password:
                        Text("适用于使用用户名和密码的本地 MeshCentral 账户。")
                    case .sso:
                        Text("如果你的 MeshCentral 账户通过外部提供商（Microsoft、Google、OIDC、SAML 等）登录，请使用此项。你会通过服务器的网页完成登录。")
                    case .token:
                        Text("当身份提供商无法在应用内完成登录时使用，最常见的是仅支持通行密钥的提供商。你需要先在 MeshCentral 网页界面中创建令牌，然后粘贴到这里。")
                    }
                }

                if authMethod == .password {
                    Section("账户") {
                        TextField("用户名", text: $username)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("密码", text: $password)
                        TextField("双重验证码（如需要）", text: $twoFactorCode)
                            .keyboardType(.numberPad)
                    }
                    Section {
                        Toggle("保存密码", isOn: $savePassword)
                            .onChange(of: savePassword) { _, saves in
                                if !saves && !staySignedIn { autoConnect = false }
                            }
                        Toggle("启动时自动连接", isOn: $autoConnect)
                            .disabled(!savePassword && !staySignedIn)
                        Toggle("允许自签名证书", isOn: $allowSelfSigned)
                    } footer: {
                        Text("密码保存在 iOS 钥匙串中。自动连接需要保存密码或开启“保持登录”，并且一次只能应用于一台服务器。请仅对你信任的服务器开启证书选项——大多数自建 MeshCentral 服务器都使用自签名证书。")
                    }

                    Section {
                        Toggle("在此设备上保持登录", isOn: $staySignedIn)
                    } footer: {
                        Text("以后连接时会跳过密码和双重验证码。登录一次后，MeshRemote 会在你的 MeshCentral 账户上创建一个登录令牌并使用它。你可以随时在 MeshCentral 网页界面的“我的账户 → 安全 → 登录令牌”中撤销。")
                    }
                } else {
                    if authMethod == .token {
                        Section {
                            TextField("令牌用户名（~t:…）", text: $tokenUser)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            TextField("令牌密码", text: $tokenPass)
                                .textInputAutocapitalization(.never)
                        } header: {
                            Text("令牌")
                        } footer: {
                            Text("请先在网页浏览器中登录你的 MeshCentral 服务器，然后进入“我的账户 → 安全 → 登录令牌”并添加一个令牌。它会给你一个用户名和一个密码——将两者都填在这里。密码只显示一次。")
                        }
                    }

                    Section {
                        Toggle("启动时自动连接", isOn: $autoConnect)
                        Toggle("允许自签名证书", isOn: $allowSelfSigned)
                    } footer: {
                        Text(authMethod == .token
                             ? "令牌保存在 iOS 钥匙串中，除非你设置了过期时间，否则不会过期。你可以随时在 MeshCentral 的同一页面中撤销。"
                             : "登录后，你的会话会安全地保存在 iOS 钥匙串中。如果会话过期，系统会要求你重新登录。")
                    }
                }

                if let connectError {
                    Section {
                        Label(connectError, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.callout)
                    }
                }
            }
            .navigationTitle(existing == nil ? "添加服务器" : "编辑服务器")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if connecting {
                        ProgressView()
                    } else if authMethod == .sso {
                        Button("登录") { pendingSSOProfile = buildProfile() }
                            .disabled(host.isEmpty)
                    } else if authMethod == .token {
                        Button("连接") { connectAndSaveToken() }
                            .disabled(host.isEmpty || tokenUser.isEmpty || tokenPass.isEmpty)
                    } else {
                        Button("连接") { connectAndSave() }
                            .disabled(host.isEmpty || username.isEmpty || password.isEmpty)
                    }
                }
            }
            .sheet(item: $pendingSSOProfile) { profile in
                SSOLoginView(profile: profile) { cookie in
                    completeSSO(profile, cookie: cookie)
                }
            }
            .onAppear {
                if let existing {
                    displayName = existing.displayName
                    host = existing.host
                    username = existing.username
                    allowSelfSigned = existing.allowSelfSigned
                    autoConnect = existing.autoConnect
                    authMethod = existing.authMethod
                    urlKey = existing.urlKey
                    staySignedIn = existing.staySignedIn
                    let stored = existing.password
                    password = stored ?? ""
                    savePassword = stored != nil
                    if let token = existing.loginToken {
                        tokenUser = token.user
                        tokenPass = token.pass
                    }
                }
            }
        }
    }

    /// Builds a profile from the current form fields (without touching the Keychain).
    /// Rewrites a pasted URL into a bare host, moving any ?key= it carried into
    /// the login key field. Runs when the field loses focus rather than on each
    /// keystroke, so it never fights someone typing an address by hand.
    private func normalizeHostField() {
        guard let parsed = ServerAddress.parse(host) else { return }
        if host != parsed.host { host = parsed.host }
        // Don't clobber a key the user entered themselves.
        if let key = parsed.key, urlKey.trimmingCharacters(in: .whitespaces).isEmpty {
            urlKey = key
        }
    }

    private func buildProfile() -> ServerProfile {
        normalizeHostField()
        var profile = existing ?? ServerProfile()
        profile.displayName = displayName
        profile.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.allowSelfSigned = allowSelfSigned
        profile.authMethod = authMethod
        profile.urlKey = urlKey.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.staySignedIn = staySignedIn
        // A token profile always has durable credentials, so auto-connect is
        // never gated on a saved password.
        profile.autoConnect = autoConnect && (authMethod == .sso || authMethod == .token
                                              || savePassword || staySignedIn)
        return profile
    }

    /// True when an edit points this profile at a different account or server.
    /// A login token minted for the old one must then be dropped: startConnect
    /// prefers a stored token, so keeping it would sign in as the previous user —
    /// or send that user's durable token to a server that never issued it.
    private func accountChanged(_ profile: ServerProfile) -> Bool {
        guard let existing else { return false }
        return existing.host != profile.host
            || existing.username != profile.username
            || existing.authMethod != profile.authMethod
    }

    private func connectAndSave() {
        let profile = buildProfile()
        connecting = true
        connectError = nil
        let connection = MeshServerConnection(profile: profile)
        Task {
            defer { connecting = false }
            do {
                try await connection.connect(password: password,
                                             token: twoFactorCode.isEmpty ? nil : twoFactorCode)
                // Cleared only now that the new login worked, so a failed edit
                // leaves the original server's token intact.
                if accountChanged(profile) { profile.loginToken = nil }
                // "Stay signed in": mint a durable login token now, while we hold a
                // valid (2FA-satisfied) session, so future connects skip it entirely.
                if staySignedIn {
                    if profile.loginToken == nil, let token = await connection.createLoginToken() {
                        profile.loginToken = token
                    }
                } else {
                    profile.loginToken = nil   // opted out — stop using any stored token
                }
                onSave(profile, savePassword ? password : "")
                app.connection = connection
                dismiss()
            } catch {
                connectError = connection.failureMessage(for: error)
            }
        }
    }

    /// Verifies a hand-entered login token before saving it, so a typo surfaces
    /// here rather than as a mysterious failure on the next launch.
    private func connectAndSaveToken() {
        let profile = buildProfile()
        connecting = true
        connectError = nil
        let connection = MeshServerConnection(profile: profile)
        let user = tokenUser.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = tokenPass.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            defer { connecting = false }
            do {
                try await connection.connect(tokenUser: user, tokenPass: pass)
                profile.loginToken = (user, pass)   // Keychain
                onSave(profile, "")
                app.connection = connection
                dismiss()
            } catch {
                connectError = connection.failureMessage(for: error)
            }
        }
    }

    /// The SSO web login succeeded and handed back a session cookie. `profile` is
    /// the same instance the web view used, so its id (and Keychain items) are stable.
    private func completeSSO(_ profile: ServerProfile, cookie: String) {
        // Cleared up front, unlike connectAndSave: this path saves the edited
        // profile before connecting, so a stale token would otherwise outlive
        // a failed connect and be sent to the new server on the next tap.
        if accountChanged(profile) { profile.loginToken = nil }
        profile.sessionCookie = cookie          // store in Keychain
        onSave(profile, "")                     // persist the profile
        connecting = true
        connectError = nil
        let connection = MeshServerConnection(profile: profile)
        Task {
            defer { connecting = false }
            do {
                try await connection.connect(sessionCookie: cookie)
                // Mint a durable login token so future launches skip the web login.
                if let token = await connection.createLoginToken() {
                    profile.loginToken = token
                    profile.sessionCookie = nil
                }
                app.connection = connection
                dismiss()
            } catch {
                connectError = "已登录，但无法打开会话。请重试。"
            }
        }
    }
}
