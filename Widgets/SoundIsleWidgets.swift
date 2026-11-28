import SwiftUI
import UIKit
import WidgetKit

@main
struct SoundIsleWidgets: WidgetBundle {
    var body: some Widget {
        RecordWidget()
        ListeningPositionWidget()
        CassetteWidget()
        PracticeWidget()
        LyricWidget()
        LyricSpotlightWidget()
        LyricPageWidget()
        CoverWidget()
        SongPosterWidget()
        SongTitleWidget()
    }
}

struct PlaybackEntry: TimelineEntry {
    var date: Date
    var track: WidgetPlaybackSnapshot?
    var lyricColors: WidgetLyricColors? = nil
    var artwork: UIImage? = nil

    static var sample: Self {
        let now = Date.now
        return Self(date: now, track: WidgetPlaybackSnapshot(title: "潮汐来信", artist: "声屿声音实验室", position: 18,
                                                             duration: 32, isPlaying: false, updatedAt: now,
                                                             lyrics: [.init(time: 0, text: "让声音，成为身边的风景"),
                                                                      .init(time: 16, text: "把思绪交给缓缓起伏的旋律"),
                                                                      .init(time: 24, text: "此刻，只需要听见自己")]))
    }
}

struct WidgetArtistCredit: View {
    let artist: String
    var font: Font = .caption
    var lines = 1

    var body: some View {
        Text(verbatim: artist)
            .font(font)
            .foregroundStyle(.secondary)
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
            .privacySensitive()
    }
}

extension WidgetPlaybackSnapshot {
    var artistCredit: String? {
        let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct PlaybackProvider: TimelineProvider {
    var includesLyrics = false
    var includesArtwork = false

    func placeholder(in context: Context) -> PlaybackEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PlaybackEntry) -> Void) {
        completion(context.isPreview ? .sample : currentEntry())
    }

    private func currentEntry() -> PlaybackEntry {
        let track = WidgetPlaybackSnapshot.read()
        return PlaybackEntry(date: .now, track: track, lyricColors: includesLyrics ? .read() : nil,
                             artwork: includesArtwork ? WidgetArtworkFiles.image(for: track?.artworkKey) : nil)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaybackEntry>) -> Void) {
        let entry = currentEntry()
        let now = entry.date
        guard !includesArtwork, let track = entry.track, let interval = track.playbackInterval(at: now) else {
            completion(Timeline(entries: [entry], policy: .never))
            return
        }
        var entries = [entry]
        var policy: TimelineReloadPolicy = .never
        if includesLyrics, let lines = track.lyrics {
            for line in lines {
                let boundary = interval.lowerBound.addingTimeInterval(line.time)
                guard boundary > now, boundary < interval.upperBound else { continue }
                if entries.count >= 100 {
                    policy = .after(boundary)
                    break
                }
                var next = entry
                next.date = boundary
                entries.append(next)
            }
        }
        // The last entry freezes the clock and switches the button back to play even
        // if the app stops here and WidgetKit delays the next provider request.
        var last = entry
        last.date = interval.upperBound
        entries.append(last)
        completion(Timeline(entries: entries, policy: policy))
    }
}

private struct RecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleRecord", provider: PlaybackProvider()) { entry in
            RecordFace(entry: entry)
        }
        .configurationDisplayName("黑胶唱片")
        .description("让最近播放的歌以一张黑胶唱片的样子留在空间里。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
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
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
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

    }

    @ViewBuilder private var disc: some View {
        if let track = entry.track {
            let action: WidgetTransportAction = track.showsPause(at: entry.date) ? .pause : .play
            Toggle(isOn: action == .pause, intent: WidgetTransportIntent(action)) {
                discArtwork
            }
            .toggleStyle(WidgetPlaybackToggleStyle())
            .foregroundStyle(.black)
            .font(.caption.bold())
            .accessibilityLabel(action == .play ? "播放" : "暂停")
            .accessibilityIdentifier("widget.transport.\(action.rawValue)")
        } else {
            discArtwork
        }
    }

    private var discArtwork: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [.black, .gray, .black, Color(white: 0.26), .black], center: .center))
            ForEach([0.93, 0.83, 0.73, 0.63], id: \.self) { fraction in
                Circle().stroke(.white.opacity(0.30), lineWidth: 0.7).scaleEffect(fraction)
            }
            Circle().fill(Color(red: 0.52, green: 0.89, blue: 0.74)).scaleEffect(0.42).widgetAccentable()

        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.track?.title ?? "还没有播放记录")
                .font((family != .systemSmall ? Font.title2 : .headline).weight(.semibold))
                .lineLimit(family != .systemSmall ? 2 : 1)
            if let artist = entry.track?.artistCredit {
                WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
            } else if entry.track == nil {
                Text("打开声屿，选一首歌").font(.caption).lineLimit(1)
            }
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
            HStack {
                Image(systemName: "waveform").widgetAccentable()
                Spacer()
                if let track = entry.track {
                    if family.hasPosterSpace { WidgetControl(action: .previous) }
                    WidgetControl(action: track.showsPause(at: entry.date) ? .pause : .play)
                    if family != .systemSmall { WidgetControl(action: .next) }
                }
            }
            Spacer(minLength: 3)
            Text(entry.track?.title ?? "还没有播放记录")
                .font((family.hasPosterSpace ? Font.largeTitle : (family == .systemMedium ? .title2 : .headline)).weight(.bold)).lineLimit(1)
                .privacySensitive(entry.track != nil)
            if let artist = entry.track?.artistCredit {
                WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
            } else if entry.track == nil {
                Text("打开声屿，选一首歌").font(.caption).lineLimit(1)
            }
            if let track = entry.track, track.duration > 0 {
                Spacer(minLength: 2)
                clock(track)
                    .font((family.hasPosterSpace ? Font.headline : .caption2).monospacedDigit()).privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.07, green: 0.09, blue: 0.24), Color(red: 0.19, green: 0.11, blue: 0.27)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }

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
            ProgressView(value: track.elapsed(at: entry.date), total: track.duration)
                .tint(.white).widgetAccentable()
            HStack {
                Text(clockLabel(track.elapsed(at: entry.date)))
                Spacer()
                Text(clockLabel(track.duration))
            }
        }
    }

    private func clockLabel(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
