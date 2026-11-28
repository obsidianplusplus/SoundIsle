import SwiftUI
import AppIntents

@main
struct SoundIsleApp: App {
    @State private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    init() {
        let store = AppStore()
        _store = State(initialValue: store)
        let transport = WidgetTransport(store: store)
        AppDependencyManager.shared.add(dependency: transport)
    }

    var body: some Scene {
        WindowGroup {
            AppContainer()
                .environment(store)
                .environment(\.soundIsleTheme, store.theme)
                .tint(store.theme.accent)
                .task {
                    await store.start()
#if DEBUG && targetEnvironment(simulator)
                    if ProcessInfo.processInfo.arguments.contains("--check-widget-intents") {
                        await store.checkDemoWidgetIntents()
                    }
#endif
#if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--verify-continuous-playback") {
                        await store.verifyContinuousPlayback()
                    } else if ProcessInfo.processInfo.arguments.contains("--verify-real-playback") {
                        await store.verifyRealPlayback()
                    }
#endif
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { store.savePlayback() }
        }
        .defaultSize(width: 1220, height: 820)
        .windowResizability(.contentMinSize)
    }
}

private struct AppContainer: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        @Bindable var store = store
        RootView()
            .modifier(WidgetLyricColorSync())
            .frame(minWidth: 1000, minHeight: 710)
            .ornament(attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
                NowPlayingBar().padding(.top, 20)
            }
            .sheet(isPresented: $store.showLogin) { NavigationStack { PhoneLoginView() } }
            .sheet(isPresented: $store.showSettings) { SettingsView() }
            .sheet(isPresented: $store.showNowPlaying) { NowPlayingView() }
            .sheet(isPresented: Binding(get: { store.showQueue && !store.showNowPlaying }, set: { store.showQueue = $0 })) { QueueView() }
            .alert("暂时无法完成", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.dismissError() } })) {
                Button("知道了", role: .cancel) { store.dismissError() }
            } message: { Text(store.errorMessage ?? "请稍后重试。") }
            .overlay(alignment: .top) {
                if let toast = store.toastMessage {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 22).padding(.vertical, 14)
                        .glassBackgroundEffect(in: Capsule())
                        .padding(.top, 16)
                        .allowsHitTesting(false)
                        .task(id: toast) {
                            try? await Task.sleep(for: .seconds(2.5))
                            if !Task.isCancelled, store.toastMessage == toast { store.toastMessage = nil }
                        }
                }
            }
    }
}

extension WidgetTransport {
    @MainActor init(store: AppStore) {
        var sequence: UInt64 = 0
        self.init { action in
            sequence &+= 1
            let request = sequence
            let player = store.player
            guard player.currentTrack != nil else { throw MusicError.message("请先在声屿中选择一首歌。") }
            var loading: Task<Void, Never>?
            switch action {
            case .play:
                if !player.wantsPlayback { loading = player.resumePlayback() }
            case .pause:
                player.pausePlayback()
            case .previous: loading = player.previous()
            case .next: loading = player.next()
            case .rewind: player.seek(to: player.lyricPlaybackPosition - 15)
            case .forward: player.seek(to: player.lyricPlaybackPosition + 15)
            }
            let selected = player.currentTrack?.id
            let needsAudio = player.wantsPlayback && !player.isPlaying
            await loading?.value
            guard request == sequence, selected == player.currentTrack?.id else { return }
            store.savePlayback(immediately: false)
            if let message = player.errorMessage, action == .play || action == .next || action == .previous {
                throw MusicError.message(message)
            }
            // A cold AudioPlaybackIntent keeps the background host eligible to run.
            // Keep it until AVPlayer has finished the bookmark seek and audio is running.
            if needsAudio, UIApplication.shared.applicationState != .active {
                let clock = ContinuousClock()
                let deadline = clock.now + (player.isPreparingSeekIndex ? .seconds(30) : .seconds(12))
                var previous = player.lyricPlaybackPosition
                while request == sequence, selected == player.currentTrack?.id, player.wantsPlayback {
                    try Task.checkCancellation()
                    let position = player.lyricPlaybackPosition
                    if player.isPlaying, position > previous + 0.005 { return }
                    previous = position
                    guard clock.now < deadline else { throw MusicError.message("等待音频开始播放超时。") }
                    try await Task.sleep(for: .milliseconds(60))
                }
                if request == sequence, selected == player.currentTrack?.id, let message = player.errorMessage {
                    throw MusicError.message(message)
                }
            }
        }
    }
}
