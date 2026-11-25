import SwiftUI

struct NowPlayingBar: View {
    @Environment(AppStore.self) private var store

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
                        .foregroundStyle(store.isLiked(track) ? Color.accentMint : .primary)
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
                            Circle().fill(Color.accentMint).frame(width: 5, height: 5).offset(x: 5, y: -4)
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
            AlbumArtwork(url: store.player.currentTrack?.artworkURL, palette: store.player.currentTrack?.palette ?? "mint")
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开当前播放")
    }

    private var trackInformation: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(store.player.currentTrack?.title ?? "从一首歌开始")
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .accessibilityIdentifier("player.bar.title")
            Text(store.player.currentTrack?.artist ?? "挑选喜欢的声音，留一点时间给自己")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if store.player.currentTrack != nil {
                ProgressView(value: min(store.player.position, max(1, store.player.duration)), total: max(1, store.player.duration))
                    .tint(.accentMint)
                    .frame(maxWidth: 245)
                    .accessibilityLabel("播放进度")
                    .accessibilityValue("\(DurationText.format(store.player.position))，共 \(DurationText.format(store.player.duration))")
            }
        }
        .frame(width: 270, alignment: .leading)
    }
}

private struct TransportControls: View {
    @Environment(AppStore.self) private var store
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
                .foregroundStyle(.black.opacity(0.9))
                .background(Color.accentMint, in: Circle())
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .hoverEffect()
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
                    .tint(showLyrics ? .accentMint : .primary)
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
                AlbumArtwork(url: track.artworkURL, palette: track.palette)
                    .frame(width: 290, height: 290)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .shadow(color: .black.opacity(0.2), radius: 25, y: 16)
                trackTitle(track)
                PlaybackTimeline()
                HStack(spacing: 28) {
                    Button {
                        store.player.shuffle.toggle()
                    } label: {
                        Image(systemName: "shuffle")
                            .foregroundStyle(store.player.shuffle ? Color.accentMint : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.player.shuffle ? "关闭随机播放" : "开启随机播放")
                    TransportControls()
                    Button {
                        store.player.repeatMode = store.player.repeatMode.next
                    } label: {
                        Image(systemName: store.player.repeatMode.symbol)
                            .foregroundStyle(store.player.repeatMode == .off ? Color.secondary : .accentMint)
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
                Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 2)
            Button {
                store.toggleLike(track)
            } label: {
                Image(systemName: store.isLiked(track) ? "heart.fill" : "heart")
                    .foregroundStyle(store.isLiked(track) ? Color.accentMint : .primary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(store.isLiked(track) ? "取消喜欢" : "喜欢这首歌")
        }
    }
}

private struct PlaybackTimeline: View {
    @Environment(AppStore.self) private var store
    @State private var isScrubbing = false
    @State private var draftPosition: Double = 0

    var body: some View {
        VStack(spacing: 3) {
            Slider(
                value: Binding(get: { min(max(0, isScrubbing ? draftPosition : store.player.position), max(1, store.player.duration)) }, set: { draftPosition = $0 }),
                in: 0...max(1, store.player.duration),
                onEditingChanged: { editing in
                    if editing {
                        draftPosition = store.player.position
                    } else {
                        store.player.seek(to: draftPosition)
                    }
                    isScrubbing = editing
                }
            )
            .tint(.accentMint)
            .accessibilityLabel("播放进度")
            .accessibilityIdentifier("player.seek")
            HStack {
                Text(DurationText.format(isScrubbing ? draftPosition : store.player.position))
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

private struct LyricsPanel: View {
    @Environment(AppStore.self) private var store

    private var activeID: Double? {
        store.player.lyrics.last(where: { $0.time <= store.player.position })?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Label(store.isDemo ? "此刻的声音" : "歌词", systemImage: "quote.bubble")
                    .font(.subheadline.weight(.medium))
                Spacer()
                if store.isDemo {
                    Text("器乐体验").font(.caption).foregroundStyle(.secondary)
                }
            }
            if store.player.lyrics.isEmpty {
                ContentUnavailableView("听见旋律的留白", systemImage: "music.note", description: Text("这首歌暂时没有可显示的歌词。"))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 28) {
                            ForEach(store.player.lyrics) { line in
                                Button {
                                    store.player.seek(to: line.time)
                                } label: {
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(line.text)
                                            .font(.system(size: 26, weight: .semibold))
                                            .foregroundStyle(line.id == activeID ? Color.primary : Color.secondary)
                                        if let translation = line.translation, !translation.isEmpty {
                                            Text(translation).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(line.id)
                                .accessibilityLabel("\(line.text)，跳转到 \(DurationText.format(line.time))")
                            }
                        }
                        .padding(.vertical, 60)
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: activeID) { _, value in
                        if let value { proxy.scrollTo(value, anchor: .center) }
                    }
                }
            }
        }
        .padding(24)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 26))
    }
}

struct QueueView: View {
    @Environment(AppStore.self) private var store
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
    let track: Track

    private var isCurrent: Bool { store.player.currentTrack?.id == track.id }

    var body: some View {
        HStack(spacing: 14) {
            Button {
                store.player.playQueued(track)
            } label: {
                HStack(spacing: 14) {
                    AlbumArtwork(url: track.artworkURL, palette: track.palette)
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title).font(.subheadline.weight(.medium)).foregroundStyle(isCurrent ? Color.accentMint : .primary).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if isCurrent {
                        Image(systemName: store.player.isPlaying ? "waveform" : "pause.fill").foregroundStyle(Color.accentMint)
                    }
                    Text(track.durationLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
