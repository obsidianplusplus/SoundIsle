import SwiftUI

@main
struct SoundIsleApp: App {
    @State private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            AppContainer()
                .environment(store)
                .environment(\.soundIsleTheme, store.theme)
                .tint(store.theme.accent)
                .task {
                    await store.start()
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
