import SwiftUI

struct RootView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 225, max: 270)
        } detail: {
            VStack(spacing: 0) {
                detailHeader
                if let playlist = store.selectedPlaylist {
                    PlaylistDetailView(playlist: playlist)
                } else {
                    sectionContent
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(theme.accent)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 30) {
            IsleBrand().padding(.horizontal, 22).padding(.top, 30)
            VStack(alignment: .leading, spacing: 7) {
                Text("你的音乐空间").font(.caption).foregroundStyle(.tertiary).padding(.horizontal, 18).padding(.bottom, 9)
                ForEach(AppSection.allCases) { section in
                    Button {
                        store.selectedSection = section
                        store.selectedPlaylist = nil
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: section.symbol).font(.system(size: 19, weight: .medium)).frame(width: 25)
                            Text(section.title).font(.body.weight(store.selectedSection == section ? .semibold : .regular))
                            Spacer()
                            if section == .library && !store.playlists.isEmpty {
                                Text(store.playlistCountLabel).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 15)
                        .foregroundStyle(store.selectedSection == section ? theme.accent : Color.primary.opacity(0.73))
                        .background(store.selectedSection == section ? theme.accent.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 16)))
                    .accessibilityIdentifier("nav.\(section.rawValue)")
                    .accessibilityAddTraits(store.selectedSection == section ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 24)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Circle().fill(store.isAuthenticated ? theme.accent : Color.secondary).frame(width: 6, height: 6)
                    Text(store.isAuthenticated ? "QQ 音乐已登录" : "正在体验声屿").font(.caption).foregroundStyle(.secondary)
                }
                Button {
                    if store.isAuthenticated { store.selectedSection = .profile; store.selectedPlaylist = nil }
                    else { store.showLogin = true }
                } label: {
                    HStack(spacing: 11) {
                        if store.isAuthenticated {
                            AccountAvatar(url: store.profile?.avatarURL, size: 40)
                        } else {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 34, weight: .light))
                                .foregroundStyle(theme.accent)
                                .frame(width: 40, height: 40)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(store.isAuthenticated ? store.nickname : "登录 QQ 音乐").font(.subheadline.weight(.medium)).lineLimit(1).truncationMode(.tail)
                            Text(store.isAuthenticated ? "查看我的音乐" : "手机号快捷登录").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 16)))
                HStack {
                    Text("QQ 音乐 · 第三方客户端").font(.system(size: 10)).foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    Button { store.showSettings = true } label: { Image(systemName: "gearshape").font(.subheadline).frame(width: 32, height: 32) }
                        .buttonStyle(IsleHoverButtonStyle(shape: Circle())).accessibilityLabel("播放与账号设置")
                }
            }
            .padding(.horizontal, 22).padding(.bottom, 22)
        }
    }

    private var detailHeader: some View {
        HStack(spacing: 14) {
            if store.selectedPlaylist != nil {
                Button { store.selectedPlaylist = nil } label: {
                    Image(systemName: "chevron.left").font(.body.weight(.medium)).frame(width: 38, height: 38)
                }
                .buttonStyle(IsleHoverButtonStyle(shape: Circle())).accessibilityLabel("返回\(store.selectedSection.title)")
            }
            Text(store.selectedPlaylist == nil ? store.selectedSection.title : "歌单")
                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Spacer()
            if store.isDemo {
                Text("体验模式").font(.caption.weight(.medium)).foregroundStyle(theme.accent)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.accent.opacity(0.09), in: Capsule())
            }
            Button { store.selectedSection = .search; store.selectedPlaylist = nil } label: {
                Image(systemName: "magnifyingglass").frame(width: 38, height: 38)
            }
            .buttonStyle(IsleHoverButtonStyle(shape: Circle())).accessibilityLabel("搜索音乐")
            Button { store.showSettings = true } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 38, height: 38)
            }
            .buttonStyle(IsleHoverButtonStyle(shape: Circle())).accessibilityLabel("设置")
        }
        .padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 8)
    }

    @ViewBuilder private var sectionContent: some View {
        switch store.selectedSection {
        case .discover: DiscoverView()
        case .search: SearchView()
        case .library: LibraryView()
        case .profile: ProfileView()
        }
    }
}

struct DiscoverView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("音乐，与你同在。").font(.system(size: 31, weight: .semibold)).tracking(-0.6)
                        Text(store.isDemo ? "在这里，找到属于自己的频率" : "\(store.nickname)，今天想听点什么？").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    FeaturePill(title: "此刻，慢下来", symbol: "headphones")
                }
                hero
                playlists
                tracks
                if store.isDemo {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                        Text("当前展示体验歌单与原创器乐。登录后连接你的 QQ 音乐资料库。")
                    }
                    .font(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 30).padding(.top, 18).padding(.bottom, 36)
        }
        .refreshable { await store.loadHome() }
    }

    private var hero: some View {
        let playlist = store.featuredPlaylists.first
        return ZStack(alignment: .leading) {
            LinearGradient(colors: [Color(red: 0.13, green: 0.29, blue: 0.25), Color(red: 0.28, green: 0.42, blue: 0.33)], startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 7) {
                        Circle().fill(theme.accent).frame(width: 5, height: 5)
                        Text(store.isDemo ? "SOUND ISLE SELECTED" : "QQ MUSIC SELECTED").font(.system(size: 10, weight: .semibold)).tracking(2.2).foregroundStyle(theme.accent)
                    }
                    Text(playlist?.title ?? "让好音乐\n留在此刻")
                        .font(.system(size: 35, weight: .semibold)).tracking(-0.8)
                        .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.75)
                        .frame(maxWidth: 370, alignment: .leading)
                    Text(heroSubtitle(playlist))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.63)).lineLimit(2)
                    HStack(spacing: 12) {
                        Button {
                            if let first = store.recommendedTracks.first { Task { await store.play(first, context: store.recommendedTracks) } }
                        } label: {
                            Label("即刻聆听", systemImage: "play.fill").font(.subheadline.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 2)
                        }
                        .buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
                        .disabled(store.recommendedTracks.isEmpty)
                        .accessibilityIdentifier("discover.play")
                        if let playlist {
                            Button { Task { await store.openPlaylist(playlist) } } label: {
                                Image(systemName: "arrow.up.right").frame(width: 40, height: 40)
                                    .foregroundStyle(.white)
                                    .background(.white.opacity(0.12), in: Circle())
                            }
                                .buttonStyle(IsleHoverButtonStyle(shape: Circle()))
                                .accessibilityLabel("打开\(playlist.title)")
                        }
                    }
                }
                .padding(30)
                Spacer(minLength: 0)
                HeroRecordArtwork(url: playlist?.artworkURL, palette: playlist?.palette ?? "mint")
                    .frame(width: 235, height: 235).padding(.trailing, 30)
            }
        }
        .frame(minHeight: 285)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.12)))
    }

    private func heroSubtitle(_ playlist: MusicPlaylist?) -> String {
        guard let playlist, !playlist.subtitle.isEmpty else { return "让每一次聆听，都有新的相遇" }
        return playlist.subtitle
    }

    private var playlists: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeading(title: "为你精选", subtitle: "让每一种心情，都有一个去处", actionTitle: "我的歌单") { store.selectedSection = .library }
            if store.isLoading && store.featuredPlaylists.isEmpty {
                ProgressView("正在寻找好音乐").frame(maxWidth: .infinity, minHeight: 130)
            } else if store.featuredPlaylists.isEmpty {
                IsleEmptyState(symbol: "square.stack", title: "暂时没有推荐歌单", message: "下拉刷新，再寻找一些新的声音。")
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 18)], alignment: .leading, spacing: 20) {
                    ForEach(store.featuredPlaylists.prefix(4)) { playlist in
                        PlaylistCard(playlist: playlist)
                    }
                }
            }
        }
    }

    private var tracks: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: store.isDemo ? "从这一首开始" : "值得一听", subtitle: store.isDemo ? "声屿原创器乐 · 戴上耳机，短暂出走" : "为今天准备的新声音")
            ForEach(store.recommendedTracks.prefix(6).enumerated(), id: \.element.id) { index, track in
                TrackRow(track: track, index: index, source: .recommended)
            }
        }
    }
}

private struct HeroRecordArtwork: View {
    var url: URL?
    var palette: String

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.13)).frame(width: 226, height: 226)
            ForEach(0..<8, id: \.self) { index in
                Circle().stroke(.white.opacity(0.06), lineWidth: 1).padding(CGFloat(index * 9 + 4))
            }
            AlbumArtwork(url: url, palette: palette, cornerRadius: 100)
                .frame(width: 156, height: 156)
            Circle().fill(Color(red: 0.18, green: 0.31, blue: 0.26)).frame(width: 15, height: 15)
                .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 1))
        }
        .rotationEffect(.degrees(-13))
        .shadow(color: .black.opacity(0.19), radius: 22, x: 4, y: 15)
        .accessibilityHidden(true)
    }
}

struct PlaylistCard: View {
    @Environment(AppStore.self) private var store
    var playlist: MusicPlaylist
    @State private var confirmDelete = false

    var body: some View {
        Button {
            Task { await store.openPlaylist(playlist) }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                AlbumArtwork(url: playlist.artworkURL, palette: playlist.palette)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 4) { Image(systemName: "music.note.list"); Text("\(playlist.trackCount) 首") }
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background(.black.opacity(0.18), in: Capsule()).padding(10)
                    }
                Text(playlist.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Text(playlist.subtitle.isEmpty ? playlist.curator : playlist.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 22)))
        .accessibilityLabel("歌单，\(playlist.title)，\(playlist.trackCount) 首")
        .accessibilityIdentifier("playlist.\(playlist.id)")
        .contextMenu {
            Button("打开歌单", systemImage: "music.note.list") { Task { await store.openPlaylist(playlist) } }
            if playlist.isOwned {
                Button("删除歌单", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .confirmationDialog("删除「\(playlist.title)」？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除歌单", role: .destructive) { Task { await store.deletePlaylist(playlist) } }
            Button("取消", role: .cancel) { }
        } message: {
            Text(store.isDemo ? "这会删除本机的这张体验歌单。" : "这会从你的 QQ 音乐账号删除这张歌单，操作无法撤销。")
        }
    }
}

struct SearchView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    @FocusState private var searchFocused: Bool

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("找到心里的那首歌").font(.system(size: 31, weight: .semibold)).tracking(-0.6)
                    Text("歌曲、歌手，或一段熟悉的旋律").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索歌曲、歌手或专辑", text: $store.searchQuery)
                        .textFieldStyle(.plain).focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit { Task { await store.search() } }
                        .accessibilityIdentifier("searchField")
                    if !store.searchQuery.isEmpty {
                        Button { store.searchQuery = ""; store.searchResults = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(IsleHoverButtonStyle(shape: Circle())).accessibilityLabel("清除搜索")
                    }
                    Button("搜索") { searchFocused = false; Task { await store.search() } }
                        .buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
                        .disabled(store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(12).padding(.leading, 6)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))

                searchContent
            }
            .padding(30)
        }
        .task(id: store.searchQuery) {
            if store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { await store.search(); return }
            do { try await Task.sleep(for: .milliseconds(450)); try Task.checkCancellation(); await store.search(ifNeeded: true) }
            catch { }
        }
    }

    @ViewBuilder private var searchContent: some View {
        if store.isSearching && store.searchResults.isEmpty {
            ProgressView("正在搜索").frame(maxWidth: .infinity, minHeight: 220)
        } else if store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                Text(store.isDemo ? "试着从这些声音开始" : "灵感，从一个名字开始").font(.headline)
                HStack(spacing: 12) {
                    ForEach(store.isDemo ? ["潮汐", "夜航", "清晨"] : ["周杰伦", "陈奕迅", "纯音乐"], id: \.self) { word in
                        Button(word) { store.searchQuery = word }
                            .buttonStyle(.bordered)
                    }
                }
                IsleEmptyState(symbol: "waveform.path", title: "下一首好歌，正在等你", message: store.isDemo ? "体验模式可搜索本地原创器乐。登录后搜索 QQ 音乐曲库。" : "输入关键词，在 QQ 音乐曲库中寻找你喜欢的声音。")
            }
        } else if store.searchResults.isEmpty && !store.searchPaging.failed {
            IsleEmptyState(symbol: "magnifyingglass", title: "没有找到相关歌曲", message: "试试更短的关键词，或换一个歌手名字。")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeading(title: "歌曲", subtitle: "已找到 \(store.searchResults.count) 首\(store.isDemo ? "体验内容" : "歌曲")")
                PagedTracks(tracks: store.searchResults, source: .search, paging: store.searchPaging, load: store.loadSearchPage)
            }
        }
    }
}

private enum LibraryFilter: String, CaseIterable {
    case all = "全部歌单", created = "我创建的", collected = "我收藏的"
}

private enum LibraryCollection: String, Identifiable {
    case liked, recent
    var id: String { rawValue }
    var title: String { self == .liked ? "我喜欢的音乐" : "最近播放" }
}

struct LibraryView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    @State private var filter = LibraryFilter.all
    @State private var collection: LibraryCollection?
    @State private var showCreatePlaylist = false
    @State private var newPlaylistTitle = ""
    @State private var isCreating = false

    private var filteredPlaylists: [MusicPlaylist] {
        switch filter {
        case .all: store.playlists
        case .created: store.ownedPlaylists
        case .collected: store.playlists.filter { !$0.isOwned }
        }
    }

    var body: some View {
        let displayed = filteredPlaylists
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("每一首，都有你的故事").font(.system(size: 29, weight: .semibold)).tracking(-0.6)
                        Text(store.isDemo ? "在体验空间收藏你喜欢的声音" : "你的 QQ 音乐歌单，都在这里").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { Task { await store.refreshLibrary() } } label: { Image(systemName: "arrow.clockwise").frame(width: 40, height: 40) }
                        .buttonStyle(.bordered).buttonBorderShape(.circle).accessibilityLabel("刷新我的歌单").disabled(store.libraryPaging.isLoading)
                }
                HStack(spacing: 16) {
                    collectionCard(title: "我喜欢的音乐", subtitle: "\(store.likedTracks.count)\(store.likesHasMore ? "+" : "") 首心动", symbol: "heart.fill", color: Color(red: 0.91, green: 0.55, blue: 0.57)) { collection = .liked }
                    collectionCard(title: "最近播放", subtitle: "\(store.recentTracks.count) 首聆听足迹", symbol: "clock.arrow.circlepath", color: theme.accent) { collection = .recent }
                }
                HStack {
                    Text("我的歌单").font(.title3.weight(.semibold))
                    Spacer()
                    Button("新建", systemImage: "plus") { newPlaylistTitle = ""; showCreatePlaylist = true }
                        .buttonStyle(.bordered).disabled(isCreating)
                        .accessibilityIdentifier("library.createPlaylist")
                    Picker("歌单分类", selection: $filter) {
                        ForEach(LibraryFilter.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
                    }
                    .pickerStyle(.segmented).frame(maxWidth: 350)
                }
                if store.libraryPaging.isLoading && store.playlists.isEmpty {
                    ProgressView("正在同步歌单").frame(maxWidth: .infinity, minHeight: 220)
                } else if displayed.isEmpty && !store.libraryPaging.failed {
                    IsleEmptyState(symbol: "square.stack", title: "这里还没有歌单", message: store.isDemo ? "当前分类暂无体验歌单，可以切换到全部歌单。" : "在 QQ 音乐创建或收藏歌单后，下拉刷新即可同步。")
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 22)], alignment: .leading, spacing: 26) {
                        ForEach(displayed.enumerated(), id: \.element.id) { index, playlist in
                            PlaylistCard(playlist: playlist)
                                .background {
                                    if filter != .created, index >= displayed.count - 6 {
                                        PageTrigger(page: store.libraryPaging.automaticPage, load: store.loadLibraryPage)
                                    }
                                }
                        }
                    }
                }
                if filter != .created || store.libraryPaging.pending?.number == 1 {
                    PageFooter(paging: store.libraryPaging, load: store.loadLibraryPage,
                               showSpinner: !store.playlists.isEmpty)
                }
            }
            .padding(30)
        }
        .refreshable { await store.refreshLibrary() }
        .sheet(item: $collection) { selected in
            TrackCollectionView(collection: selected)
                .frame(minWidth: 700, idealWidth: 760, minHeight: 450, idealHeight: 560)
        }
        .alert("新建歌单", isPresented: $showCreatePlaylist) {
            TextField("歌单名称", text: $newPlaylistTitle)
                .accessibilityIdentifier("playlist.newTitle")
            Button("取消", role: .cancel) { }
            Button("创建") {
                let title = newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return }
                isCreating = true
                Task { _ = await store.createPlaylist(title: title); isCreating = false }
            }
            .disabled(newPlaylistTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("playlist.createConfirm")
        } message: {
            Text(store.isDemo ? "创建一张本机体验歌单，收藏你喜欢的声音。" : "新歌单会同步创建到你的 QQ 音乐账号。")
        }
    }

    private func collectionCard(title: String, subtitle: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(color)
                    .frame(width: 58, height: 58).background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 21))
        }
        .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 21)))
    }
}

private struct TrackCollectionView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    let collection: LibraryCollection

    var body: some View {
        let tracks = collection == .liked ? store.likedTracks : store.recentTracks
        let paging = collection == .liked ? store.likesPaging : CatalogPagination()
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(collection.title).font(.title2.weight(.semibold))
                    Text("\(tracks.count) 首音乐").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 40, height: 40) }
                    .buttonStyle(.bordered).buttonBorderShape(.circle).accessibilityLabel("关闭")
            }
            if let track = tracks.first {
                Button("播放全部", systemImage: "play.fill") { Task { await store.play(track, context: tracks) } }
                    .buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
                ScrollView {
                    PagedTracks(tracks: tracks, source: collection == .liked ? .liked : .recent,
                                paging: paging, load: store.loadLikesPage)
                }
            } else if paging.isLoading || paging.failed {
                PageFooter(paging: paging, load: store.loadLikesPage)
            } else {
                IsleEmptyState(symbol: "music.note", title: "故事即将开始", message: "喜欢或播放一首歌后，就能在这里找到它。")
            }
        }
        .padding(28)
    }
}

struct PlaylistDetailView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store
    var playlist: MusicPlaylist

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center, spacing: 26) {
                    AlbumArtwork(url: playlist.artworkURL, palette: playlist.palette)
                        .frame(width: 205, height: 205)
                    VStack(alignment: .leading, spacing: 14) {
                        FeaturePill(title: store.isDemo ? "体验歌单" : "QQ 音乐歌单", symbol: "music.note.list")
                        Text(playlist.title).font(.system(size: 30, weight: .semibold)).tracking(-0.6).lineLimit(3)
                        Text(playlist.curator).font(.subheadline).foregroundStyle(.secondary)
                        if !playlist.subtitle.isEmpty { Text(playlist.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                        Text("\(playlist.trackCount) 首音乐").font(.caption).foregroundStyle(.tertiary)
                        Button("播放全部", systemImage: "play.fill") {
                            if let first = store.playlistTracks.first { Task { await store.play(first, context: store.playlistTracks) } }
                        }
                        .buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
                        .disabled(store.playlistTracks.isEmpty)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if store.isPlaylistLoading && store.playlistTracks.isEmpty {
                    ProgressView("正在加载歌单").frame(maxWidth: .infinity, minHeight: 190)
                } else if store.playlistTracks.isEmpty && !store.playlistPaging.failed {
                    IsleEmptyState(symbol: "music.note.list", title: "这张歌单还没有歌曲", message: "在 QQ 音乐添加歌曲后，重新打开即可同步。")
                } else {
                    PagedTracks(tracks: store.playlistTracks, source: .playlist, playlist: playlist,
                                paging: store.playlistPaging, load: store.loadPlaylistPage)
                }
            }
            .padding(30)
        }
        .refreshable { await store.openPlaylist(playlist) }
    }
}

struct ProfileView: View {
    @Environment(\.soundIsleTheme) private var theme
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                profileHeader
                if store.isAuthenticated {
                    HStack(spacing: 16) {
                        ProfileStat(value: store.playlistCountLabel, label: "我的歌单", symbol: "square.stack")
                        ProfileStat(value: "\(store.likedTracks.count)\(store.likesHasMore ? "+" : "")", label: "喜欢的音乐", symbol: "heart")
                        ProfileStat(value: "\(store.recentTracks.count)", label: "本机最近播放", symbol: "clock")
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeading(title: "音乐与偏好")
                    profileAction(title: "我的歌单", subtitle: "创建与收藏的音乐片刻", symbol: "square.stack") { store.selectedSection = .library }
                    profileAction(title: "播放与账号设置", subtitle: "首选音质、歌词颜色与账号", symbol: "slider.horizontal.3") { store.showSettings = true }
                    profileAction(title: "刷新资料库", subtitle: "同步 QQ 音乐上的最新歌单与收藏", symbol: "arrow.clockwise") {
                        Task { await store.refreshLibrary() }
                    }
                }
                aboutCard
                if store.isAuthenticated {
                    Button("退出登录", role: .destructive) { Task { await store.logout() } }.buttonStyle(.bordered)
                }
            }
            .padding(30)
        }
    }

    private var profileHeader: some View {
        HStack(spacing: 22) {
            AccountAvatar(url: store.profile?.avatarURL, size: 98)
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isAuthenticated ? store.nickname : "你好，听歌的人").font(.system(size: 29, weight: .semibold)).lineLimit(2)
                Text(store.isAuthenticated ? "好音乐，让生活多一点共鸣" : "登录 QQ 音乐，让熟悉的收藏与你相伴")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let membership = store.profile?.membership, !membership.isEmpty {
                    FeaturePill(title: membership, symbol: "crown")
                } else if store.isAuthenticated {
                    FeaturePill(title: "QQ 音乐已登录", symbol: "checkmark.circle")
                } else {
                    Button("手机号登录", systemImage: "iphone") { store.showLogin = true }
                        .buttonStyle(.borderedProminent).tint(theme.accent).foregroundStyle(theme.onAccent)
                        .accessibilityIdentifier("profile.login")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { IsleBrand(compact: true); Spacer(); Text("visionOS 27").font(.caption).foregroundStyle(.secondary) }
            Text("让声音，成为身边的风景。").font(.headline)
            Text("声屿是独立开发的 QQ 音乐第三方客户端。音乐内容和账号权益以 QQ 音乐实际返回为准。体验模式使用本地生成的原创器乐。")
                .font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
        }
        .padding(24).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 22))
    }

    private func profileAction(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: 20, weight: .regular)).foregroundStyle(theme.accent).frame(width: 32)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.body).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 17).padding(.horizontal, 14)
        }
        .buttonStyle(IsleHoverButtonStyle(shape: RoundedRectangle(cornerRadius: 15)))
    }
}

private struct ProfileStat: View {
    @Environment(\.soundIsleTheme) private var theme
    var value: String
    var label: String
    var symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(theme.accent)
            Text(value).font(.title.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Prefetch within the last visible rows. The footer also covers a fast jump
/// directly to the end and filters with a short first page.
private struct PageTrigger: View {
    let page: CatalogPagination.Page?
    let load: (CatalogPagination.Page) async -> Void

    var body: some View {
        if let page {
            Color.clear
                .onScrollVisibilityChange(threshold: 0.01) { visible in
                    if visible { Task { await load(page) } }
                }
                .id(page.id)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

private struct PageFooter: View {
    let paging: CatalogPagination
    let load: (CatalogPagination.Page) async -> Void
    var showSpinner = true

    var body: some View {
        if let page = paging.pending {
            if paging.failed {
                Button("重新加载", systemImage: "arrow.clockwise") { Task { await load(page) } }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            } else if paging.isLoading {
                if showSpinner {
                    ProgressView().accessibilityLabel("正在加载")
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            } else {
                PageTrigger(page: page, load: load)
                    .frame(height: 2)
            }
        }
    }
}

private struct PagedTracks: View {
    let tracks: [Track]
    let source: TrackListSource
    var playlist: MusicPlaylist?
    let paging: CatalogPagination
    let load: (CatalogPagination.Page) async -> Void

    var body: some View {
        LazyVStack(spacing: 5) {
            ForEach(tracks.enumerated(), id: \.element.id) { index, track in
                TrackRow(track: track, index: index, source: source, playlist: playlist)
                    .background {
                        if index >= tracks.count - 4 {
                            PageTrigger(page: paging.automaticPage, load: load)
                        }
                    }
            }
            PageFooter(paging: paging, load: load)
        }
    }
}
