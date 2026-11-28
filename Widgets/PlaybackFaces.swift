import SwiftUI
import WidgetKit

private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

struct CassetteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleCassette", provider: PlaybackProvider()) { entry in
            CassetteFace(entry: entry)
        }
        .configurationDisplayName("随身听")
        .description("在磁带上查看曲名和歌手，用面板按钮播放、暂停或切歌。")
        .supportedFamilies(families)
        .supportedMountingStyles([.elevated, .recessed])
    }
}

private struct CassetteFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        VStack(spacing: family.hasPosterSpace ? 16 : (family == .systemSmall ? 4 : 6)) {
            HStack(spacing: 9) {
                ForEach(0..<2) { i in
                    if i == 1 { Spacer(minLength: 4) }
                    ZStack {
                        Circle().strokeBorder(lineWidth: 2)
                        Image(systemName: "gearshape.fill").font(.system(size: family.hasPosterSpace ? 29 : 13))
                    }
                    .frame(width: family.hasPosterSpace ? 58 : 26, height: family.hasPosterSpace ? 58 : 26)
                }
            }
            .padding(.horizontal, family == .systemMedium ? 30 : 12)
            .padding(.vertical, family == .systemSmall ? 3 : 4)
            .frame(maxWidth: .infinity)
            .foregroundStyle(Color.white.opacity(0.85))
            .background(.black.opacity(0.4), in: Capsule())
            .accessibilityHidden(true)

            VStack(spacing: 2) {
                Text(entry.track?.title ?? "还没有播放记录")
                    .font((family.hasPosterSpace ? Font.title : .headline).weight(.semibold)).lineLimit(family.hasPosterSpace ? 2 : 1)
                if let artist = entry.track?.artistCredit {
                    WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
                } else if entry.track == nil {
                    Text("打开声屿，选一首歌").font(.caption).lineLimit(1)
                }
            }
            .privacySensitive(entry.track != nil)
            if let track = entry.track {
                HStack(spacing: family != .systemSmall ? 18 : 5) {
                    WidgetControl(action: .previous)
                    WidgetControl(action: track.showsPause(at: entry.date) ? .pause : .play, prominent: true)
                    WidgetControl(action: .next)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.44, green: 0.20, blue: 0.12), Color(red: 0.21, green: 0.11, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct PracticeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIslePractice", provider: PlaybackProvider()) { entry in
            PracticeFace(entry: entry)
        }
        .configurationDisplayName("精听面板")
        .description("查看歌手与播放位置，轻点向前或向后跳转十五秒。")
        .supportedFamilies(families)
        .supportedMountingStyles([.elevated, .recessed])
    }
}

private struct PracticeFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 4 : 5) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.track?.title ?? "还没有播放记录")
                    .font((family.hasPosterSpace ? Font.title3 : .subheadline).weight(.semibold)).lineLimit(1)
                if let artist = entry.track?.artistCredit {
                    WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
                }
            }
            .privacySensitive(entry.track != nil)
            if let track = entry.track {
                Group {
                    if let interval = track.playbackInterval(at: entry.date) {
                        Text(timerInterval: interval, countsDown: false, showsHours: false)
                    } else {
                        Text(Duration.seconds(track.elapsed(at: entry.date).rounded(.down)).formatted(.time(pattern: .minuteSecond)))
                    }
                }
                .font(.system(size: family.hasPosterSpace ? 72 : (family == .systemMedium ? 41 : 30), weight: .medium, design: .rounded))
                .monospacedDigit().privacySensitive()
                HStack(spacing: family != .systemSmall ? 15 : 5) {
                    WidgetControl(action: .rewind)
                    WidgetControl(action: track.showsPause(at: entry.date) ? .pause : .play, prominent: true)
                    WidgetControl(action: .forward)
                }
            } else {
                Text("打开声屿，选一首歌").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.11, green: 0.18, blue: 0.28), Color(red: 0.08, green: 0.28, blue: 0.32)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct LyricWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleLyrics", provider: PlaybackProvider(includesLyrics: true)) { entry in
            LyricFace(entry: entry)
        }
        .configurationDisplayName("歌词卡")
        .description("把当前歌词和歌手放在眼前，中号卡片还会显示下一句。")
        .supportedFamilies(families)
        .supportedMountingStyles([.elevated, .recessed])
        .widgetTexture(.paper)
    }
}

private struct LyricFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let lines = entry.track?.lyrics ?? []
        let index = entry.track?.lyricIndex(at: entry.date)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.track?.title ?? "歌词卡")
                        .font((family.hasPosterSpace ? Font.title3 : .caption).weight(.semibold))
                        .lineLimit(1)
                    if let artist = entry.track?.artistCredit {
                        WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption2)
                    }
                }
                .privacySensitive(entry.track != nil)
                Spacer(minLength: 4)
                if let track = entry.track {
                    WidgetControl(action: track.showsPause(at: entry.date) ? .pause : .play)
                }
            }
            .frame(minHeight: 36)
            if let index {
                if family.hasPosterSpace, index > 0 {
                    Text(verbatim: lines[index - 1].text)
                        .font(.body).lineLimit(2)
                        .foregroundStyle(entry.lyricColor(active: false, mode: mode)).privacySensitive()
                }
                Text(verbatim: lines[index].text)
                    .font((family.hasPosterSpace ? Font.title : (family == .systemMedium ? .title3 : .headline)).weight(.semibold))
                    .lineLimit(3).minimumScaleFactor(0.8)
                    .foregroundStyle(entry.lyricColor(active: true, mode: mode)).privacySensitive()
                if family != .systemSmall, lines.indices.contains(index + 1) {
                    Text(verbatim: lines[index + 1].text)
                        .font(.subheadline).lineLimit(1)
                        .foregroundStyle(entry.lyricColor(active: false, mode: mode)).privacySensitive()
                }
            } else if let first = lines.first {
                Text("前奏").font(.caption)
                Text(verbatim: first.text).font(.headline).lineLimit(2)
                    .foregroundStyle(entry.lyricColor(active: false, mode: mode)).privacySensitive()
            } else {
                Text(entry.track == nil ? "打开声屿，选一首歌" : "当前没有同步歌词")
                    .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : Color.primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.26, green: 0.16, blue: 0.31), Color(red: 0.15, green: 0.13, blue: 0.23)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
