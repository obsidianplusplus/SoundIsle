import SwiftUI

extension Color {
    static let isleSoftText = Color.primary.opacity(0.62)
}

struct ArtworkPalette {
    let dark: Color
    let middle: Color
    let light: Color
    let symbol: String

    init(_ name: String) {
        switch name {
        case "purple":
            dark = Color(red: 0.18, green: 0.15, blue: 0.31)
            middle = Color(red: 0.47, green: 0.38, blue: 0.65)
            light = Color(red: 0.90, green: 0.75, blue: 0.89)
            symbol = "moon.stars"
        case "amber":
            dark = Color(red: 0.41, green: 0.27, blue: 0.16)
            middle = Color(red: 0.74, green: 0.48, blue: 0.31)
            light = Color(red: 0.99, green: 0.84, blue: 0.56)
            symbol = "sun.max"
        case "blue":
            dark = Color(red: 0.10, green: 0.23, blue: 0.36)
            middle = Color(red: 0.32, green: 0.48, blue: 0.65)
            light = Color(red: 0.69, green: 0.87, blue: 0.97)
            symbol = "sparkle"
        default:
            dark = Color(red: 0.10, green: 0.27, blue: 0.24)
            middle = Color(red: 0.30, green: 0.52, blue: 0.43)
            light = Color(red: 0.79, green: 0.91, blue: 0.65)
            symbol = "water.waves"
        }
    }
}

struct AlbumArtwork: View {
    var url: URL? = nil
    var palette: String = "mint"
    var cornerRadius: CGFloat = 18

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    generatedArtwork
                }
            } else {
                generatedArtwork
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private var generatedArtwork: some View {
        let colors = ArtworkPalette(palette)
        return GeometryReader { proxy in
            let edge = min(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(colors: [colors.light, colors.middle, colors.dark], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(colors.light.opacity(0.78))
                    .frame(width: edge * 0.25)
                    .offset(x: edge * 0.21, y: -edge * 0.23)
                ForEach(0..<6, id: \.self) { index in
                    Ellipse()
                        .stroke(colors.light.opacity(0.16 + Double(index) * 0.025), lineWidth: max(1, edge * 0.004))
                        .frame(width: edge * (0.86 + Double(index) * 0.20), height: edge * (0.43 + Double(index) * 0.13))
                        .rotationEffect(.degrees(-28))
                        .offset(x: -edge * 0.05, y: edge * 0.23)
                }
                Image(systemName: colors.symbol)
                    .font(.system(size: edge * 0.15, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.75))
                    .offset(x: -edge * 0.23, y: -edge * 0.22)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

struct IsleBrand: View {
    @Environment(\.soundIsleTheme) private var theme
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 15).fill(theme.accent)
                Image(systemName: "waveform.path")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(theme.onAccent)
            }
            .frame(width: compact ? 40 : 48, height: compact ? 40 : 48)
            VStack(alignment: .leading, spacing: 3) {
                Text("声屿").font(.system(size: compact ? 23 : 27, weight: .semibold))
                Text("SOUND ISLE").font(.system(size: 9, weight: .semibold)).tracking(2.3).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("声屿，QQ 音乐第三方客户端")
    }
}

struct SectionHeading: View {
    var title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title3.weight(.semibold))
                if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .hoverEffect()
            }
        }
    }
}

struct IsleEmptyState: View {
    @Environment(\.soundIsleTheme) private var theme
    var symbol: String
    var title: String
    var message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(theme.accent)
                .frame(height: 58)
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity, minHeight: 260)
    }
}

struct FeaturePill: View {
    var title: String
    var symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.primary.opacity(0.07), in: Capsule())
    }
}

struct TrackRow: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    var track: Track
    var index: Int? = nil
    var context: [Track] = []
    var playlist: MusicPlaylist? = nil
    private var isCurrent: Bool { store.player.currentTrack?.id == track.id }

    var body: some View {
        HStack(spacing: 14) {
            Button {
                Task { await store.play(track, context: context) }
            } label: {
                trackContent
            }
            .buttonStyle(.plain)
            .hoverEffect()
            .accessibilityLabel("播放，\(track.title)，\(track.artist)")
            .accessibilityIdentifier("track.play.\(track.id)")
            .accessibilityValue(track.requiresVIP ? "需要会员权益" : "标准曲目")

            if track.requiresVIP {
                Text("VIP").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.accent)
                    .padding(.horizontal, 5).padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.accent.opacity(0.4)))
                    .accessibilityLabel("需要对应会员权益")
            }
            Text(track.durationLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 42)
            Button { store.toggleLike(track) } label: {
                Image(systemName: store.isLiked(track) ? "heart.fill" : "heart")
                    .foregroundStyle(store.isLiked(track) ? theme.accent : Color.secondary)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .hoverEffect()
            .accessibilityLabel(store.isLiked(track) ? "取消喜欢 \(track.title)" : "喜欢 \(track.title)")
            .accessibilityIdentifier("track.like.\(track.id)")
            Menu {
                trackActions
            } label: {
                Image(systemName: "ellipsis").frame(width: 38, height: 42)
            }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("\(track.title)的更多操作")
            .accessibilityIdentifier("track.more.\(track.id)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isCurrent ? theme.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 14))
        .contextMenu {
            Button("播放", systemImage: "play") { Task { await store.play(track, context: context) } }
            trackActions
        }
    }

    @ViewBuilder private var trackActions: some View {
        Button("加入播放队列", systemImage: "text.badge.plus") { store.player.enqueue(track) }
        Button(store.isLiked(track) ? "取消喜欢" : "我喜欢", systemImage: "heart") { store.toggleLike(track) }
        let ownedPlaylists = store.playlists.filter(\.isOwned)
        if !ownedPlaylists.isEmpty {
            Menu("添加到歌单", systemImage: "music.note.list") {
                ForEach(ownedPlaylists) { target in
                    Button(target.title) { Task { await store.addToPlaylist(track: track, playlist: target) } }
                }
            }
        }
        if let playlist, playlist.isOwned {
            Button("从歌单移除", systemImage: "minus.circle", role: .destructive) {
                Task { await store.removeFromPlaylist(track: track, playlist: playlist) }
            }
        }
    }

    private var trackContent: some View {
        HStack(spacing: 14) {
            if let index {
                Group {
                    if isCurrent && store.player.isPlaying {
                        Image(systemName: "waveform").foregroundStyle(theme.accent)
                    } else {
                        Text(String(format: "%02d", index + 1)).foregroundStyle(.tertiary)
                    }
                }
                .font(.caption.monospacedDigit())
                .frame(width: 24)
            }
            AlbumArtwork(url: track.artworkURL, palette: track.palette, cornerRadius: 9)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 5) {
                Text(track.title).font(.body.weight(.medium)).foregroundStyle(isCurrent ? theme.accent : Color.primary).lineLimit(1)
                Text("\(track.artist) · \(track.album)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}
