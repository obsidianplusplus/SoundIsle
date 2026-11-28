import SwiftUI

struct NowPlayingBar: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme

    var body: some View {
        HStack(spacing: 20) {
            artworkButton
            trackInformation
            Spacer(minLength: 5)
            if let track = store.player.currentTrack {
                Button {
                    store.toggleLike(track)
                } label: {
                    Image(systemName: store.isLiked(track) ? "heart.fill" : "heart")
                        .foregroundStyle(store.isLiked(track) ? theme.accent : .primary)
                }
                .accessibilityLabel(store.isLiked(track) ? "取消喜欢" : "喜欢这首歌")
                .buttonStyle(.borderless)
            }
            TransportControls(compact: true)
            Button {
                store.showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .overlay(alignment: .topTrailing) {
                        if !store.player.queue.isEmpty {
                            Circle().fill(theme.accent).frame(width: 5, height: 5).offset(x: 5, y: -4)
                        }
                    }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("播放队列，\(store.player.queue.count) 首")
            .accessibilityIdentifier("player.queue")
            Button {
                store.showNowPlaying = true
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("展开播放器")
            .accessibilityIdentifier("player.expand")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(width: 800)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 32))
    }

    private var artworkButton: some View {
        Button {
            store.showNowPlaying = true
        } label: {
            AlbumArtwork(url: store.player.currentTrack?.artworkURL, palette: store.player.currentTrack?.palette ?? "mint", cornerRadius: 13)
                .frame(width: 62, height: 62)

        }
        .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 13)))
        .accessibilityLabel("打开当前播放")
    }

    private var trackInformation: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(store.player.currentTrack?.title ?? "从一首歌开始")
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .accessibilityIdentifier("player.bar.title")
            HStack(spacing: 8) {
                Text(store.player.currentTrack?.artist ?? "挑选喜欢的声音，留一点时间给自己")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if store.player.currentTrack != nil {
                    AudioQualityMenu(compact: true)
                        .fixedSize()
                }
            }
            if store.player.currentTrack != nil {
                MiniPlaybackProgress()
            }
        }
        .frame(width: 270, alignment: .leading)
    }
}

private struct MiniPlaybackProgress: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme

    var body: some View {
        let player = store.player
        ProgressView(value: min(player.position, max(1, player.duration)), total: max(1, player.duration))
            .tint(theme.accent)
            .frame(maxWidth: 245)
            .accessibilityLabel("播放进度")
            .accessibilityValue("\(DurationText.format(player.position))，共 \(DurationText.format(player.duration))")
    }
}

private struct TransportControls: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 12 : 24) {
            Button {
                store.player.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(compact ? .body : .title2)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("上一首")
            .accessibilityIdentifier("player.previous")
            Button {
                store.player.togglePlayback()
            } label: {
                Group {
                    if store.player.isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: store.player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: compact ? 20 : 28, weight: .semibold))
                            .offset(x: store.player.isPlaying ? 0 : 1)
                    }
                }
                .frame(width: compact ? 46 : 68, height: compact ? 46 : 68)
                .foregroundStyle(theme.onAccent)
                .background(theme.accent, in: Circle())

            }
            .buttonStyle(IsleHoverButtonStyle(shape: Circle()))
            .accessibilityLabel(store.player.isLoading ? "停止加载" : (store.player.isPlaying ? "暂停" : "播放"))
            .accessibilityIdentifier("player.playPause")
            .disabled(store.player.currentTrack == nil)
            Button {
                store.player.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(compact ? .body : .title2)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("下一首")
            .accessibilityIdentifier("player.next")
        }
        .disabled(store.player.currentTrack == nil)
    }
}

struct NowPlayingView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var showLyrics = true

    var body: some View {
        NavigationStack {
            Group {
                if let track = store.player.currentTrack {
                    playingContent(track)
                } else {
                    ContentUnavailableView {
                        Label("把喜欢的声音留在身边", systemImage: "waveform")
                    } description: {
                        Text("从发现、搜索或我的歌单中选择一首歌。")
                    }
                }
            }
            .navigationTitle("正在播放")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("player.nowPlaying.close")
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        showLyrics.toggle()
                    } label: {
                        Label(showLyrics ? "收起歌词" : "显示歌词", systemImage: "quote.bubble")
                    }
                    .tint(showLyrics ? theme.accent : .primary)
                    Button("播放队列", systemImage: "list.bullet") { store.showQueue = true }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("player.nowPlaying.queue")
                }
            }
        }
        .frame(width: showLyrics ? 930 : 580, height: 720)
        .sheet(isPresented: Binding(get: { store.showQueue }, set: { store.showQueue = $0 })) { QueueView() }
    }

    private func playingContent(_ track: Track) -> some View {
        HStack(spacing: 44) {
            VStack(spacing: 22) {
                AlbumArtwork(url: track.artworkURL, palette: track.palette, cornerRadius: 28)
                    .frame(width: 290, height: 290)
                    .shadow(color: .black.opacity(0.2), radius: 25, y: 16)
                trackTitle(track)
                PlaybackTimeline(trackID: track.id).id(track.id)
                HStack(spacing: 28) {
                    Button {
                        store.player.shuffle.toggle()
                    } label: {
                        Image(systemName: "shuffle")
                            .foregroundStyle(store.player.shuffle ? theme.accent : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.player.shuffle ? "关闭随机播放" : "开启随机播放")
                    TransportControls()
                    Button {
                        store.player.repeatMode = store.player.repeatMode.next
                    } label: {
                        Image(systemName: store.player.repeatMode.symbol)
                            .foregroundStyle(store.player.repeatMode == .off ? Color.secondary : theme.accent)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.player.repeatMode.title)
                }
                VolumeControl()
                if let error = store.player.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: 375)
            if showLyrics {
                LyricsPanel()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 28)
    }

    private func trackTitle(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 15) {
            VStack(alignment: .leading, spacing: 7) {
                Text(track.title).font(.title2.weight(.semibold)).lineLimit(2)
                    .accessibilityIdentifier("player.nowPlaying.title")
                HStack(spacing: 9) {
                    Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    AudioQualityMenu()
                        .fixedSize()
                }
            }
            Spacer(minLength: 2)
            Button {
                store.toggleLike(track)
            } label: {
                Image(systemName: store.isLiked(track) ? "heart.fill" : "heart")
                    .foregroundStyle(store.isLiked(track) ? theme.accent : .primary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(store.isLiked(track) ? "取消喜欢" : "喜欢这首歌")
        }
    }
}

private struct PlaybackTimeline: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    let trackID: String
    @State private var isScrubbing = false
    @State private var draftPosition: Double?

    private func commitDraft() {
        guard let target = draftPosition else { return }
        draftPosition = nil
        if store.player.currentTrack?.id == trackID { store.player.seek(to: target) }
    }

    var body: some View {
        VStack(spacing: 3) {
            Slider(
                value: Binding(get: { min(max(0, draftPosition ?? store.player.position), max(1, store.player.duration)) },
                               set: { draftPosition = $0 }),
                in: 0...max(1, store.player.duration),
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing { commitDraft() }
                }
            )
            // Accessibility and keyboard adjustments can set the value without a drag.
            .onChange(of: draftPosition) { _, value in
                if !isScrubbing, value != nil { commitDraft() }
            }
            .disabled(store.player.duration <= 0)
            .tint(theme.accent)
            .accessibilityLabel("播放进度")
            .accessibilityIdentifier("player.seek")
            HStack {
                Text(DurationText.format(draftPosition ?? store.player.position))
                    .accessibilityIdentifier("player.elapsed")
                Spacer()
                Text(DurationText.format(store.player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

private struct VolumeControl: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme

    var body: some View {
        @Bindable var player = store.player
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill").font(.caption)
            Slider(value: $player.volume, in: 0...1)
                .tint(.secondary)
                .accessibilityLabel("音量")
            Image(systemName: "speaker.wave.3.fill").font(.caption)
        }
        .foregroundStyle(.secondary)
        .frame(width: 260)
    }
}

private struct AudioQualityMenu: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    var compact = false

    private var displayedTitle: String {
        if store.isLocalPlayback { return "本机音频" }
        return store.selectedAudioQuality?.title ?? "音质"
    }

    var body: some View {
        Menu {
            if store.isLocalPlayback {
                Text("体验模式使用随附的本机音频")
                Text("登录后可选择在线歌曲的播放音质")
            } else {
                ForEach(store.qualityChoices) { quality in
                    Button {
                        Task { await store.changeAudioQuality(to: quality) }
                    } label: {
                        let title = quality.streamLabel
                        if store.selectedAudioQuality == quality {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                    .disabled(store.isChangingAudioQuality || store.isResolvingPlayback)
                }
                if store.qualityChoices.isEmpty {
                    Text(store.isLookingUpQualities ? "正在识别本曲音质" : "暂无可选音源")
                } else if store.player.currentTrack == nil {
                    Text("将用于下一首在线歌曲")
                } else if store.qualityChoices.contains(where: \.requiresInspection) {
                    Text("空间音源的实际输出由系统和当前音频设备决定")
                }
                if store.canInspectSpatialQualities {
                    Button("识别更多空间音质") { store.inspectSpatialQualities() }
                }
            }
        } label: {
            HStack(spacing: compact ? 4 : 6) {
                if store.isChangingAudioQuality {
                    ProgressView().controlSize(.mini)
                } else if !compact {
                    Image(systemName: "waveform.path")
                }
                Text(displayedTitle)
                if compact { Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)) }
            }
            .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            .foregroundStyle(theme.onAccent)
            .padding(.horizontal, compact ? 9 : 13)
            .padding(.vertical, compact ? 4 : 7)
            .background(theme.accent, in: Capsule())
        }
        .buttonStyle(IsleHoverButtonStyle(shape: Capsule()))
        .accessibilityLabel(store.isLocalPlayback ? "本机体验音频" : "播放音质，\(store.player.qualityLabel)")
        .accessibilityIdentifier(compact ? "player.quality.compact" : "player.quality")
    }

}

private struct LyricsPanel: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var followsPlayback = true
    private var colors = LyricColorPreferences()

    private var activeID: Double? {
        store.player.activeLyricID
    }

    // Position, scale and emphasis share one transition so a line hands off as a unit.
    private var lineMotion: Animation {
        .timingCurve(0.77, 0, 0.175, 1, duration: 0.25)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label(store.isLocalPlayback ? "此刻的声音" : "歌词", systemImage: "quote.bubble")
                .font(.subheadline.weight(.medium))
            if !store.player.lyrics.isEmpty {
                lyricScroll
            } else if store.isLoadingLyrics {
                ProgressView("正在载入歌词")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.player.currentTrack != nil, !store.isLocalPlayback,
                      store.player.actualQuality == nil, store.player.errorMessage == nil {
                ContentUnavailableView("播放后载入歌词", systemImage: "quote.bubble",
                                       description: Text("点按播放，从上次的位置继续。"))
            } else {
                ContentUnavailableView("听见旋律的留白", systemImage: "music.note", description: Text("这首歌暂时没有可显示的歌词。"))
            }
        }
        .padding(24)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 26))
    }

    private var lyricScroll: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        let lines = store.player.lyrics
                        let current = activeID
                        let palette = colors.palette
                        ForEach(lines.enumerated(), id: \.element.id) { index, line in
                            let end = index + 1 < lines.count ? lines[index + 1].time : store.player.duration
                            LyricRow(line: line, end: end, isActive: line.id == current, palette: palette, motion: lineMotion) {
                                followsPlayback = true
                                store.player.seek(to: line.seekTime)
                                center(line.id, using: proxy, animated: !reduceMotion)
                            }
                            .id(line.id)
                        }
                    }
                    .padding(.vertical, max(80, geometry.size.height / 2 - 44))
                }
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("lyrics.scroll")
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.08),
                        .init(color: .black, location: 0.88),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                .onScrollPhaseChange { _, phase in
                    // Programmatic .animating scrolls keep following; only a real drag takes over.
                    if phase == .interacting { followsPlayback = false }
                }
                .onChange(of: activeID, initial: true) { previous, value in
                    guard followsPlayback else { return }
                    center(value ?? store.player.lyrics.first?.id, using: proxy,
                           animated: previous != nil && previous != value && !reduceMotion)
                }
                .onChange(of: store.player.lyricsRevision) { _, _ in
                    guard followsPlayback else { return }
                    center(activeID ?? store.player.lyrics.first?.id, using: proxy, animated: false)
                }
                .onChange(of: store.player.currentTrack?.id) { _, _ in
                    followsPlayback = true
                    center(activeID ?? store.player.lyrics.first?.id, using: proxy, animated: false)
                }
                .overlay(alignment: .bottomTrailing) {
                    Group {
                        if !followsPlayback {
                            Button {
                                followsPlayback = true
                                center(activeID ?? store.player.lyrics.first?.id, using: proxy, animated: !reduceMotion)
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(theme.onAccent)
                                    .frame(width: 44, height: 44)
                                    .background(theme.accent, in: Circle())
                            }
                            .buttonStyle(IsleHoverButtonStyle(shape: Circle()))
                            .accessibilityLabel("回到当前歌词")
                            .accessibilityIdentifier("lyrics.follow")
                            .transition(.opacity)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: followsPlayback)
                }
            }
        }
    }

    private func center(_ id: Double?, using proxy: ScrollViewProxy, animated: Bool) {
        guard let id else { return }
        if animated {
            withAnimation(lineMotion) { proxy.scrollTo(id, anchor: .center) }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { proxy.scrollTo(id, anchor: .center) }
        }
    }
}

private struct LyricRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let line: LyricLine
    let end: Double
    let isActive: Bool
    let palette: LyricPalette
    let motion: Animation
    let select: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: select) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if isActive {
                        KaraokeText(line: line, end: end, palette: palette)
                    } else {
                        Text(verbatim: line.text).foregroundStyle(palette.inactive)
                    }
                }
                .font(.system(size: 32, weight: .semibold))
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)

                if let translation = line.translation, !translation.isEmpty {
                    Text(verbatim: translation)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(isActive ? palette.pending : palette.inactive)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Reserve the same layout on either side of a line change.
            .scaleEffect(isActive ? 1 : 0.82, anchor: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .animation(reduceMotion ? nil : motion, value: isActive)
        }
        .buttonStyle(IsleHoverButtonStyle(shape: shape))
        .accessibilityLabel("\(line.text)，跳转到 \(DurationText.format(line.seekTime))")
        .accessibilityValue(isActive ? "当前歌词" : "")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityIdentifier("lyrics.line.\(line.id)")
    }
}

/// Only the visible, active row samples the precise player clock.
private struct KaraokeText: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let line: LyricLine
    let end: Double
    let palette: LyricPalette

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !store.player.isPlaying || reduceMotion)) { _ in
            let position = reduceMotion ? store.player.position : store.player.lyricPlaybackPosition
            let highlight = line.highlight(at: position, endingAt: end)
            KaraokePhrase(text: line.text, highlight: highlight, playing: palette.playing,
                          pending: palette.pending, reduceMotion: reduceMotion)
        }
        .accessibilityHidden(true)
    }
}

struct QueueView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if store.player.queue.isEmpty {
                    ContentUnavailableView("队列还是空的", systemImage: "music.note.list", description: Text("选择一首歌开始播放，或将歌曲加入队列。"))
                } else {
                    List {
                        Section("\(store.player.queue.count) 首歌曲") {
                            ForEach(store.player.queue) { track in
                                QueueTrackRow(track: track)
                            }
                        }
                    }
                }
            }
            .navigationTitle("接下来播放")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("queue.done")
                }
            }
        }
        .frame(width: 620, height: 610)
    }
}

private struct QueueTrackRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.soundIsleTheme) private var theme
    let track: Track

    private var isCurrent: Bool { store.player.currentTrack?.id == track.id }

    var body: some View {
        HStack(spacing: 14) {
            Button {
                store.player.playQueued(track)
            } label: {
                HStack(spacing: 14) {
                    AlbumArtwork(url: track.artworkURL, palette: track.palette, cornerRadius: 10)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title).font(.subheadline.weight(.medium)).foregroundStyle(isCurrent ? theme.accent : .primary).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if isCurrent {
                        Image(systemName: store.player.isPlaying ? "waveform" : "pause.fill").foregroundStyle(theme.accent)
                    }
                    Text(track.durationLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 12)))
            .accessibilityLabel("播放 \(track.title)，\(track.artist)")
            .accessibilityIdentifier("queue.track.\(track.id)")
            Button {
                store.player.removeFromQueue(id: track.id)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .disabled(isCurrent)
            .accessibilityLabel("从队列移除 \(track.title)")
        }
        .padding(.vertical, 5)
    }
}
