import AppIntents

enum WidgetTransportAction: String, AppEnum {
    case play, pause, previous, next, rewind, forward
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "播放操作"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .play: "播放", .pause: "暂停", .previous: "上一首", .next: "下一首",
        .rewind: "后退 15 秒", .forward: "前进 15 秒"
    ]
}

struct WidgetTransport: Sendable {
    let send: @MainActor @Sendable (WidgetTransportAction) async throws -> Void
}

/// WidgetKit dispatches audio intents to the main app, including a cold background launch.
struct WidgetTransportIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "控制声屿播放"
    static let isDiscoverable = false
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "播放操作") var action: WidgetTransportAction
    @Dependency private var transport: WidgetTransport

    init() {}
    init(_ action: WidgetTransportAction) { self.action = action }

#if DEBUG && targetEnvironment(simulator)
    // Direct invocation in a simulator test has no system-created dependency context.
    init(_ action: WidgetTransportAction, testing transport: WidgetTransport) {
        self.action = action
        self.transport = transport
    }
#endif

    func perform() async throws -> some IntentResult {
        try await transport.send(action)
        return .result()
    }
}
