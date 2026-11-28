import SwiftUI
import WidgetKit

private let displaySizes: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .systemExtraLargePortrait]

struct LyricSpotlightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleLyricSpotlight", provider: PlaybackProvider(includesLyrics: true)) { entry in
            LyricSpotlightFace(entry: entry)
        }
        .configurationDisplayName("一句歌词")
        .description("用大字显示正在唱的一句，并在下方署上歌手名字。")
        .supportedFamilies(displaySizes)
        .supportedMountingStyles([.elevated, .recessed])
        .widgetTexture(.paper)
    }
}

struct LyricPageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleLyricPage", provider: PlaybackProvider(includesLyrics: true)) { entry in
            LyricPageFace(entry: entry)
        }
        .configurationDisplayName("歌词诗页")
        .description("把相邻几句排成诗页，显示歌手并突出当前句。")
        .supportedFamilies(displaySizes)
        .supportedMountingStyles([.elevated, .recessed])
        .widgetTexture(.paper)
    }
}

struct CoverWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleCover", provider: PlaybackProvider(includesArtwork: true)) { entry in
            CoverFace(entry: entry)
        }
        .configurationDisplayName("纯封面")
        .description("用一张完整的专辑封面和歌手署名布置桌面或墙面。")
        .supportedFamilies(displaySizes)
        .supportedMountingStyles([.elevated, .recessed])
        .contentMarginsDisabled()
        .widgetTexture(.paper)
    }
}

struct SongPosterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleSongPoster", provider: PlaybackProvider(includesArtwork: true)) { entry in
            SongPosterFace(entry: entry)
        }
        .configurationDisplayName("歌曲海报")
        .description("将封面、歌名和歌手排成一张随播放更替的音乐海报。")
        .supportedFamilies(displaySizes)
        .supportedMountingStyles([.elevated, .recessed])
        .widgetTexture(.paper)
    }
}

extension WidgetFamily {
    var hasPosterSpace: Bool {
        self == .systemLarge || self == .systemExtraLarge || self == .systemExtraLargePortrait
    }
}

extension PlaybackEntry {
    func lyricColor(active: Bool, mode: WidgetRenderingMode) -> Color {
        guard mode == .fullColor else { return active ? .primary : .secondary }
        let rgb = active ? lyricColors?.playing : lyricColors?.inactive
        guard let rgb else { return active ? .white : .white.opacity(0.72) }
        return Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                     green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    var lyricEmptyText: String {
        track == nil ? "播放音乐后显示歌词" : "当前没有同步歌词"
    }
}

private struct LyricSpotlightFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let lines = entry.track?.lyrics ?? []
        let index = entry.track?.lyricIndex(at: entry.date)
        let text = index.map { lines[$0].text } ?? lines.first?.text
        VStack(spacing: family.hasPosterSpace ? 12 : 6) {
            Text(verbatim: text ?? entry.lyricEmptyText)
                .font(.system(size: text == nil ? 17 : fontSize, weight: .medium, design: .serif))
                .lineSpacing(family.hasPosterSpace ? 8 : 3)
                .minimumScaleFactor(0.55)
                .lineLimit(family == .systemMedium ? 3 : (family.hasPosterSpace ? 7 : 4))
                .multilineTextAlignment(.center)
                .foregroundStyle(entry.lyricColor(active: index != nil, mode: mode))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .privacySensitive(text != nil)
            if let artist = entry.track?.artistCredit {
                WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
                    .layoutPriority(1)
            }
        }
        .foregroundStyle(mode == .fullColor ? Color.white : .primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.17, blue: 0.22),
                                    Color(red: 0.065, green: 0.075, blue: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var fontSize: CGFloat {
        switch family {
        case .systemSmall: 28
        case .systemMedium: 34
        case .systemLarge: 45
        default: 54
        }
    }
}

private struct LyricPageFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let lines = entry.track?.lyrics ?? []
        let index = entry.track?.lyricIndex(at: entry.date)
        let capacity = family == .systemSmall ? 2 : (family == .systemMedium ? 3 : (family == .systemExtraLargePortrait ? 7 : 5))
        let first = min(max(0, (index ?? 0) - (capacity - 1) / 2), max(0, lines.count - capacity))
        VStack(alignment: .leading, spacing: family.hasPosterSpace ? 12 : 6) {
            VStack(alignment: .leading, spacing: family.hasPosterSpace ? 12 : 5) {
                if lines.isEmpty {
                    Text(verbatim: entry.lyricEmptyText).font(.subheadline)
                } else {
                    ForEach(first..<min(first + capacity, lines.count), id: \.self) { row in
                        let active = row == index
                        Text(verbatim: lines[row].text)
                            .font(.system(size: pointSize(active: active), weight: active ? .bold : .regular))
                            .lineLimit(active ? 2 : 1)
                            .minimumScaleFactor(active ? 0.65 : 0.85)
                            .foregroundStyle(entry.lyricColor(active: active, mode: mode))
                            .layoutPriority(active ? 1 : 0)
                            .privacySensitive()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if let artist = entry.track?.artistCredit {
                WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
                    .layoutPriority(1)
            }
        }
        .foregroundStyle(mode == .fullColor ? Color.white : .primary)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.16, green: 0.12, blue: 0.14),
                                    Color(red: 0.23, green: 0.17, blue: 0.16)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func pointSize(active: Bool) -> CGFloat {
        if family.hasPosterSpace { return active ? 34 : 20 }
        return active ? 21 : 14
    }
}

private struct CoverFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Group {
            if let track = entry.track {
                VStack(spacing: 0) {
                    SleeveArtwork(entry: entry)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: track.title))
                        .privacySensitive()
                    if let artist = track.artistCredit {
                        WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, family.hasPosterSpace ? 9 : 5)
                            .layoutPriority(1)
                    }
                }
            } else {
                Text("播放音乐后显示封面").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(mode == .fullColor ? Color.white : .primary)
        .containerBackground(for: .widget) { Color(red: 0.075, green: 0.085, blue: 0.10) }
    }
}

/// Preserve the complete printed square even when the system frame is a wide
/// landscape or tall portrait. The embossed sleeve is also the offline artwork.
private struct SleeveArtwork: View {
    let entry: PlaybackEntry

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                if let image = entry.artwork {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    SleeveIllustration()
                }
            }
            .frame(width: side, height: side)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}

private struct SleeveIllustration: View {
    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(colors: [Color(red: 0.64, green: 0.82, blue: 0.73), Color(red: 0.17, green: 0.37, blue: 0.40),
                                        Color(red: 0.06, green: 0.15, blue: 0.18)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 0.87, green: 0.78, blue: 0.58))
                    .frame(width: size * 0.22, height: size * 0.22)
                    .offset(x: size * 0.21, y: -size * 0.19)
                ForEach(0..<6) { layer in
                    Ellipse().strokeBorder(Color.white.opacity(0.36), lineWidth: max(1, size * 0.007))
                        .frame(width: size * (0.76 + CGFloat(layer) * 0.21),
                               height: size * (0.43 + CGFloat(layer) * 0.13))
                        .rotationEffect(.degrees(-22))
                        .offset(x: -size * 0.22, y: size * 0.39)
                }
            }
            .frame(width: size, height: size)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

private struct SongPosterFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Group {
            if let track = entry.track {
                if family == .systemMedium || family == .systemExtraLarge {
                    HStack(spacing: family.hasPosterSpace ? 20 : 12) {
                        SleeveArtwork(entry: entry).aspectRatio(1, contentMode: .fit)
                        credits(track).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: family.hasPosterSpace ? 14 : 5) {
                        SleeveArtwork(entry: entry).frame(maxWidth: .infinity, maxHeight: .infinity)
                        credits(track)
                    }
                }
            } else {
                Text("播放音乐后显示歌曲").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color(red: 0.16, green: 0.14, blue: 0.13) : .primary)
        .privacySensitive(entry.track != nil)
        .containerBackground(for: .widget) { Color(red: 0.91, green: 0.87, blue: 0.78) }
    }

    private func credits(_ track: WidgetPlaybackSnapshot) -> some View {
        VStack(alignment: .leading, spacing: family.hasPosterSpace ? 6 : 2) {
            Text(verbatim: track.title)
                .font(.system(size: family.hasPosterSpace ? 29 : 17, weight: .bold, design: .serif))
                .minimumScaleFactor(0.7).lineLimit(family == .systemSmall ? 1 : 3)
            if let artist = track.artistCredit {
                WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .headline : .caption, lines: 2)
            }
            if family.hasPosterSpace, let album = track.album, !album.isEmpty {
                Text(verbatim: album).font(.subheadline).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SongTitleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SoundIsleSongTitle", provider: PlaybackProvider()) { entry in
            SongTitleFace(entry: entry)
        }
        .configurationDisplayName("曲名牌")
        .description("只用歌名和歌手做一块字牌。")
        .supportedFamilies(displaySizes)
        .supportedMountingStyles([.elevated, .recessed])
    }
}

private struct SongTitleFace: View {
    let entry: PlaybackEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        VStack(alignment: .leading, spacing: family.hasPosterSpace ? 18 : 6) {
            if let track = entry.track {
                Text(verbatim: track.title)
                    .font(.system(size: family.hasPosterSpace ? 57 : 28, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.55)
                    .lineLimit(family.hasPosterSpace ? 5 : 3)
                if let artist = track.artistCredit {
                    WidgetArtistCredit(artist: artist, font: family.hasPosterSpace ? .title3 : .subheadline, lines: 2)
                }
            } else {
                Text("播放音乐后显示歌名").font(.subheadline)
            }
        }
        .padding(family.hasPosterSpace ? 10 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(mode == .fullColor ? Color.white : .primary)
        .privacySensitive(entry.track != nil)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.08, green: 0.22, blue: 0.23), Color(red: 0.07, green: 0.13, blue: 0.13)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
