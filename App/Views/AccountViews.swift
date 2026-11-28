import SwiftUI
import WebKit

struct PhoneLoginView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var countryCode = "86"
    @State private var code = ""
    @State private var acceptedTerms = false
    @State private var showingCaptcha = false
    @FocusState private var focusedField: Field?
    private enum Field { case phone, code }

    private var validPhone: Bool { (6...15).contains(phone.count) && (1...3).contains(countryCode.count) }
    private var validCode: Bool { (4...8).contains(code.count) }

    var body: some View {
        ScrollView { loginForm }
        .frame(width: 540, height: 700)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("login.close")
            }
        }
        .sheet(isPresented: $showingCaptcha) { captchaContent }
        .onAppear { store.clearPhoneChallenge() }
        .onChange(of: phone) { _, value in
            phone = String(value.filter(\.isNumber).prefix(15))
            code = ""; showingCaptcha = false; store.phoneInputChanged()
        }
        .onChange(of: code) { _, value in code = String(value.filter(\.isNumber).prefix(8)) }
        .onChange(of: countryCode) { _, value in
            countryCode = String(value.filter(\.isNumber).prefix(3))
            code = ""; showingCaptcha = false; store.phoneInputChanged()
        }
    }

    @ViewBuilder private var captchaContent: some View {
        if let url = store.captchaURL { CaptchaWebView(url: url) }
    }

    private var loginForm: some View {
            VStack(alignment: .leading, spacing: 24) {
                header
                phoneFields
                message
                if store.hasPendingAccount {
                    Button("重新加载账号资料", systemImage: "arrow.clockwise") {
                        focusedField = nil
                        Task {
                            if await store.retryAccount() { code = ""; dismiss() }
                        }
                    }
                    .disabled(store.isAuthenticating)
                    .accessibilityIdentifier("login.retryAccount")
                }
                agreement
                Button {
                    focusedField = nil
                    Task {
                        if await store.login(phone: phone, code: code, countryCode: countryCode) {
                            code = ""
                            dismiss()
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        if store.isAuthenticating { ProgressView().controlSize(.small) }
                        Text(store.isAuthenticating ? "正在连接你的音乐" : "登录 QQ 音乐")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(theme.accent)
                .foregroundStyle(theme.onAccent)
                .disabled(!validPhone || !validCode || !acceptedTerms || store.isAuthenticating)
                .accessibilityIdentifier("login.submit")
                footer
            }
            .padding(36)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 15) {
            Image(systemName: "waveform")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(theme.accent)
                .frame(width: 64, height: 64)
                .background(theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
            Text("让喜欢的音乐\n来到你身边。")
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .lineSpacing(3)
            Text("手机号登录 QQ 音乐，连接你的歌单与收藏。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var phoneFields: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("手机号").font(.subheadline.weight(.medium))
            HStack(spacing: 10) {
                HStack(spacing: 2) {
                    Text("+").foregroundStyle(.secondary)
                    TextField("86", text: $countryCode)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("国家或地区代码")
                }
                .frame(width: 78)
                TextField("输入手机号", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .focused($focusedField, equals: .phone)
                    .accessibilityIdentifier("login.phone")
            }
            .textFieldStyle(.roundedBorder)
            HStack(spacing: 12) {
                TextField("短信验证码", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .code)
                    .accessibilityIdentifier("login.code")
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(ceil((store.smsRetryDate ?? .distantPast).timeIntervalSince(context.date))))
                    Button(remaining > 0 ? "\(remaining)s 后重试" : "获取验证码") {
                        focusedField = nil
                        Task {
                            if await store.requestSMS(phone: phone, countryCode: countryCode) { focusedField = .code }
                        }
                    }
                    .disabled(remaining > 0 || !validPhone || !acceptedTerms || store.isAuthenticating)
                    .frame(minWidth: 126)
                    .accessibilityIdentifier("login.sendSMS")
                }
            }
        }
        .disabled(store.isAuthenticating)
    }

    @ViewBuilder private var message: some View {
        if let message = store.authMessage, !message.isEmpty {
            Label(message, systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("login.message")
        }
        if let url = store.captchaURL {
            VStack(alignment: .leading, spacing: 8) {
                Text("QQ 音乐需要安全验证")
                    .font(.subheadline.weight(.semibold))
                Text("完成官方页面中的验证后，返回声屿并重新获取验证码。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if QQWebPolicy.allows(url) {
                    Button("打开安全验证", systemImage: "checkmark.shield") { showingCaptcha = true }
                        .accessibilityIdentifier("login.captcha")
                } else {
                    Text("安全验证地址不受支持，请稍后重新获取验证码。")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var agreement: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                acceptedTerms.toggle()
            } label: {
                Image(systemName: acceptedTerms ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(acceptedTerms ? theme.accent : Color.secondary)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("同意 QQ 音乐用户协议与隐私政策")
            .accessibilityValue(acceptedTerms ? "已同意" : "未同意")
            .accessibilityIdentifier("login.agreement")
            VStack(alignment: .leading, spacing: 5) {
                Text("我已阅读并同意")
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Link("QQ 音乐用户协议", destination: URL(string: "https://y.qq.com/m/client/intro/service.html")!)
                    Text("与").foregroundStyle(.secondary)
                    Link("隐私政策", destination: URL(string: "https://y.qq.com/m/client/intro/privacy.html")!)
                }
            }
            .font(.caption)
            .tint(theme.accent)
            .padding(.top, 2)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("声屿是独立第三方客户端。手机号和验证码由客户端直接发送至 QQ 音乐，登录凭证保存在本机钥匙串。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("先体验一下") {
                    store.enterDemo()
                    dismiss()
                }
                .buttonStyle(.borderless)
            }
            .font(.subheadline)
        }
    }
}

struct SettingsView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private var isOnlineTrack: Bool { !store.isLocalPlayback && store.player.currentTrack != nil }

    var body: some View {
        @Bindable var player = store.player
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 42))
                            .foregroundStyle(theme.accent)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("声屿 Sound Isle").font(.headline)
                            Text("QQ 音乐第三方客户端 · visionOS 27")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
                Section("播放") {
                    if store.qualityChoices.isEmpty {
                        LabeledContent("本曲音质", value: store.isLookingUpQualities ? "正在识别" : "暂无可选音源")
                    } else {
                        Picker(isOnlineTrack ? "本曲音质" : "在线音质偏好", selection: Binding(
                            get: { store.selectedAudioQuality ?? store.preferredAudioQuality },
                            set: { quality in Task { await store.changeAudioQuality(to: quality) } }
                        )) {
                            ForEach(store.qualityChoices) { quality in
                                Text(quality.title).tag(quality)
                            }
                        }
                        .disabled(store.isChangingAudioQuality || store.isResolvingPlayback)
                        .accessibilityIdentifier("settings.audioQuality")
                    }
                    if store.isChangingAudioQuality {
                        HStack(spacing: 10) {
                            ProgressView().controlSize(.small)
                            Text("正在切换音质").font(.caption).foregroundStyle(.secondary)
                        }
                    } else if isOnlineTrack {
                        LabeledContent("当前音源", value: store.player.qualityLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(store.isLocalPlayback ? "为在线音乐保存音质偏好，体验音频保持原有音质。" : "播放时只列出当前账号可用的音源。空间音频会在设备识别音轨后出现。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        Image(systemName: "speaker.wave.2")
                        Slider(value: $player.volume, in: 0...1)
                            .accessibilityLabel("播放音量")
                            .tint(theme.accent)
                    }
                    Toggle("随机播放", isOn: $player.shuffle)
                    Picker("循环方式", selection: $player.repeatMode) {
                        ForEach(RepeatMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                }
                Section("主题颜色") {
                    ThemePalettePicker(selection: Binding(
                        get: { store.theme },
                        set: { store.theme = $0 }
                    ))
                }
                Section("账户") {
                    LabeledContent("当前身份", value: store.isAuthenticated ? store.nickname : "体验访客")
                    if let membership = store.profile?.membership, !membership.isEmpty {
                        LabeledContent("会员", value: membership)
                    }
                    if store.isAuthenticated {
                        Button("退出登录", role: .destructive) {
                            Task { await store.logout() }
                        }
                    } else {
                        Text("体验模式使用本地生成的器乐音频，登录后读取你实际的 QQ 音乐资料。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("本机数据") {
                    LabeledContent("最近播放", value: "\(store.recentTracks.count) 首")
                    Button("清空本机最近播放", role: .destructive) { store.clearRecentHistory() }
                        .disabled(store.recentTracks.isEmpty)
                }
                Section("隐私与数据") {
                    Label("直接连接 QQ 音乐，无需额外服务", systemImage: "network")
                    Label("登录凭证保存在本机钥匙串", systemImage: "lock.shield")
                    Label("歌单和会员权益以 QQ 音乐返回为准", systemImage: "person.crop.circle.badge.checkmark")
                    Link(destination: URL(string: "https://y.qq.com/m/client/intro/privacy.html")!) {
                        Label("QQ 音乐隐私政策", systemImage: "arrow.up.right.square")
                    }
                }
                .font(.subheadline)
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
        .frame(width: 620, height: 680)
    }
}

struct CaptchaWebView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Label("在官方页面完成验证后，返回并重新获取验证码。", systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(16)
                if QQWebPolicy.allows(url) {
                    OfficialCaptchaWebView(url: url)
                } else {
                    ContentUnavailableView("无法打开验证页面", systemImage: "exclamationmark.shield", description: Text("仅支持 QQ 音乐与腾讯官方的 HTTPS 安全验证页面。"))
                }
            }
            .navigationTitle("QQ 音乐安全验证")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("返回登录") { dismiss() } }
            }
        }
        .frame(width: 760, height: 650)
    }
}

private struct OfficialCaptchaWebView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        if QQWebPolicy.allows(url) { view.load(URLRequest(url: url)) }
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url, QQWebPolicy.allows(url) else {
                return .cancel
            }
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
                return .cancel
            } else {
                return .allow
            }
        }
    }
}
