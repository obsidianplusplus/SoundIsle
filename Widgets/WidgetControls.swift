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
        Button(intent: WidgetTransportIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 18 : 16, weight: .semibold))
                .frame(width: prominent ? 42 : 36, height: prominent ? 42 : 36)
                .foregroundStyle(Color.white)
                .background(Color.white.opacity(prominent ? 0.24 : 0.12), in: Circle())
                .contentShape(.interaction, Circle())
                .contentShape(.hoverEffect, Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityIdentifier("widget.transport.\(action.rawValue)")
    }
}
