import SwiftUI
import WidgetKit

@main
struct SoundIsleWidgets: WidgetBundle {
    var body: some Widget {
        RecordWidget()
        ListeningPositionWidget()
    }
}

private struct PlaybackEntry: TimelineEntry {
    var date: Date
    var track: WidgetPlaybackSnapshot?

    static var sample: Self {
        let now = Date.now
        return Self(date: now, track: WidgetPlaybackSnapshot(title: "潮汐来信", artist: "声屿声音实验室", position: 18,
                                                             duration: 32, isPlaying: false, updatedAt: now))
    }
}

private struct PlaybackProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaybackEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PlaybackEntry) -> Void) {
        completion(context.isPreview ? .sample : PlaybackEntry(date: .now, track: .read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaybackEntry>) -> Void) {
        let now = Date.now
        let track = WidgetPlaybackSnapshot.read()
        let entry = PlaybackEntry(date: now, track: track)
        let policy: TimelineReloadPolicy = track?.playbackInterval(at: now).map { .after($0.upperBound) } ?? .never
        completion(Timeline(entries: [entry], policy: policy))
    }
}

private struct RecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleRecord", provider: PlaybackProvider()) { entry in
            RecordFace(entry: entry)
        }
        .configurationDisplayName("黑胶唱片")
        .description("让最近播放的歌以一张黑胶唱片的样子留在空间里。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .supportedMountingStyles([.elevated, .recessed])
        .widgetTexture(.paper)
    }
}

private struct ListeningPositionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleListeningPosition", provider: PlaybackProvider()) { entry in
            ListeningPositionFace(entry: entry)
        }
        .configurationDisplayName("播放进度")
        .description("查看曲名、歌手和已经听到的位置，轻点打开声屿。")
        .supportedFamilies([.systemSmall, .systemMedium])
        .supportedMountingStyles([.elevated, .recessed])
    }
}

private struct RecordFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 18) {
                    disc
                    details
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    disc.frame(maxWidth: .infinity)
                    details
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.20, blue: 0.19), Color(red: 0.05, green: 0.09, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var disc: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [.black, .gray, .black, Color(white: 0.26), .black], center: .center))
            ForEach([0.93, 0.83, 0.73, 0.63], id: \.self) { fraction in
                Circle().stroke(.white.opacity(0.30), lineWidth: 0.7).scaleEffect(fraction)
            }
            Circle().fill(Color(red: 0.52, green: 0.89, blue: 0.74)).scaleEffect(0.42).widgetAccentable()
            Circle().fill(Color(white: 0.1)).scaleEffect(0.085)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.track?.title ?? "还没有播放记录")
                .font((family == .systemMedium ? Font.title2 : .headline).weight(.semibold))
                .lineLimit(family == .systemMedium ? 2 : 1)
            Text(entry.track?.artist ?? "打开声屿，选一首歌")
                .font(.caption).lineLimit(1)
        }
        .privacySensitive(entry.track != nil)
    }
}

private struct ListeningPositionFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("播放进度", systemImage: "waveform")
                .font(.caption.weight(.semibold)).widgetAccentable()
            Spacer(minLength: 3)
            Text(entry.track?.title ?? "还没有播放记录")
                .font((family == .systemMedium ? Font.title2 : .headline).weight(.bold)).lineLimit(1)
                .privacySensitive(entry.track != nil)
            Text(entry.track?.artist ?? "打开声屿，选一首歌")
                .font(.caption).lineLimit(1).privacySensitive(entry.track != nil)
            if let track = entry.track, track.duration > 0 {
                Spacer(minLength: 2)
                clock(track)
                    .font(.caption2.monospacedDigit()).privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.07, green: 0.09, blue: 0.24), Color(red: 0.19, green: 0.11, blue: 0.27)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func clock(_ track: WidgetPlaybackSnapshot) -> some View {
        if let interval = track.playbackInterval(at: entry.date) {
            ProgressView(timerInterval: interval, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(.white).widgetAccentable()
            HStack {
                Text(timerInterval: interval, countsDown: false, showsHours: false)
                Spacer()
                Text(clockLabel(track.duration))
            }
        } else {
            ProgressView(value: min(track.position, track.duration), total: track.duration)
                .tint(.white).widgetAccentable()
            HStack {
                Text(clockLabel(track.position))
                Spacer()
                Text(clockLabel(track.duration))
            }
        }
    }

    private func clockLabel(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
