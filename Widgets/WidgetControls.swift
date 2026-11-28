import SwiftUI
import WidgetKit

struct WidgetControl: View {
    let action: WidgetTransportAction
    var prominent = false

    private var symbol: String {
        switch action {
        case .play: "play.fill"
        case .pause: "pause.fill"
        case .previous: "backward.end.fill"
        case .next: "forward.end.fill"
        case .rewind: "gobackward.15"
        case .forward: "goforward.15"
        }
    }

    private var label: String {
        switch action {
        case .play: "播放"
        case .pause: "暂停"
        case .previous: "上一首"
        case .next: "下一首"
        case .rewind: "后退 15 秒"
        case .forward: "前进 15 秒"
        }
    }

    var body: some View {
        Group {
            if action == .play || action == .pause {
                Toggle(isOn: action == .pause, intent: WidgetTransportIntent(action)) {
                    circle
                }
                .toggleStyle(WidgetPlaybackToggleStyle())
            } else {
                Button(intent: WidgetTransportIntent(action)) {
                    circle.overlay { Image(systemName: symbol) }
                        .contentShape(.interaction, Circle())
                        .contentShape(.hoverEffect, Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: prominent ? 18 : 16, weight: .semibold))
        .foregroundStyle(Color.white)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier("widget.transport.\(action.rawValue)")
    }

    private var circle: some View {
        Circle().fill(Color.white.opacity(prominent ? 0.24 : 0.12))
            .frame(width: prominent ? 42 : 36, height: prominent ? 42 : 36)
    }
}

struct WidgetPlaybackToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .overlay { Image(systemName: configuration.isOn ? "pause.fill" : "play.fill") }
                .contentShape(.interaction, Circle())
                .contentShape(.hoverEffect, Circle())
        }
        .buttonStyle(.plain)
    }
}
