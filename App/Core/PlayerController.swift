import AVFoundation
import MediaPlayer
import Observation

@MainActor @Observable
final class PlayerController {
    private(set) var currentTrack: Track?
    private(set) var queue: [Track] = []
    private(set) var isPlaying = false
    private(set) var isLoading = false
    private(set) var position: Double = 0 { didSet { selectLyric(at: position) } }
    private(set) var duration: Double = 0
    private(set) var actualQuality: AudioQuality?
    private(set) var qualityLabel = "音质"
    private(set) var activeLyricID: Double?
    private(set) var lyricsRevision: UInt64 = 0
    var lyrics: [LyricLine] = [] {
        didSet {
            lyricsRevision &+= 1
            selectLyric(at: position)
            updateLyricBoundaries()
        }
    }

    var wantsPlayback: Bool { playbackRequested && !isInterrupted }
    var isPreparingSeekIndex: Bool { buildsSeekIndex && pendingResumePosition != nil }

    /// The active lyric can sample the media clock between ordinary progress updates.
    var lyricPlaybackPosition: Double {
        guard isPlaying, pendingResumePosition == nil else { return position }
        let seconds = engine.currentTime().seconds
        return seconds.isFinite ? seconds : position
    }

    var volume: Float = 0.7 { didSet { engine.volume = min(1, max(0, volume)) } }
    var shuffle = false
    var repeatMode: RepeatMode = .all
    var errorMessage: String?
    @ObservationIgnored var onSelect: ((Track) -> Task<Void, Never>?)?
    @ObservationIgnored var onReload: ((Track) -> Task<Void, Never>?)?
    @ObservationIgnored var onPlaybackChanged: ((_ immediate: Bool) -> Void)?
    @ObservationIgnored private let engine = AVPlayer()
    @ObservationIgnored private var lastSystemClockUpdate: ContinuousClock.Instant?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var lyricBoundaryObserver: Any?
    @ObservationIgnored private var statusObserver: NSKeyValueObservation?
    @ObservationIgnored private var itemObserver: NSKeyValueObservation?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var shouldResume = false
    @ObservationIgnored private var playbackRequested = false
    @ObservationIgnored private var resumptionObserver: NSObjectProtocol?
    @ObservationIgnored private var failureObserver: NSObjectProtocol?
    @ObservationIgnored private var sourceURLs: [URL] = []
    @ObservationIgnored private var sourceIndex = 0
    @ObservationIgnored private var lastWorkingMediaHost: String?
    @ObservationIgnored private var usesPreciseTiming = false
    @ObservationIgnored private var buildsSeekIndex = false
    @ObservationIgnored private var sourceGeneration = UUID()
    @ObservationIgnored private var sourceWatchdog: Task<Void, Never>?
    @ObservationIgnored private var isResolvingSource = false
    @ObservationIgnored private var isInterrupted = false
    @ObservationIgnored private var pendingResumePosition: Double?
    @ObservationIgnored private var seekingTo: Double?
    @ObservationIgnored private var remoteTargets: [(MPRemoteCommand, Any)] = []
    @ObservationIgnored private var stalledObserver: NSObjectProtocol?
    @ObservationIgnored private var errorLogObserver: NSObjectProtocol?
#if DEBUG
    @ObservationIgnored private var diagnosticEvents: [String] = []
    var playbackDiagnosticSummary: String {
        let item = engine.currentItem
        let error = item?.error as NSError?
        let session = AVAudioSession.sharedInstance()
        return "position=\(position) duration=\(duration) state=\(engine.timeControlStatus.rawValue) requested=\(playbackRequested) interrupted=\(isInterrupted) source=\(sourceIndex + 1)/\(sourceURLs.count) item=\(item?.status.rawValue ?? -1) waiting=\(engine.reasonForWaitingToPlay?.rawValue ?? "none") otherAudio=\(session.isOtherAudioPlaying) candidate=\(session.isNowPlayingCandidate) error=\(error?.domain ?? "none"):\(error?.code ?? 0)"
    }
#endif

    private func selectLyric(at seconds: Double) {
        let id = LyricLine.activeIndex(in: lyrics, at: seconds).map { lyrics[$0].id }
        if id != activeLyricID { activeLyricID = id }
    }

    private func updateLyricBoundaries() {
        if let lyricBoundaryObserver { engine.removeTimeObserver(lyricBoundaryObserver) }
        lyricBoundaryObserver = nil
        guard !lyrics.isEmpty, engine.currentItem != nil else { return }
        let times = lyrics.map { NSValue(time: CMTime(seconds: $0.time, preferredTimescale: 1_000)) }
        lyricBoundaryObserver = engine.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.selectLyric(at: self.lyricPlaybackPosition)
            }
        }
    }

    init() {
        engine.volume = volume
        timeObserver = engine.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.engine.currentItem != nil else { return }
                let seconds = self.engine.currentTime().seconds
                self.position = self.pendingResumePosition ?? (seconds.isFinite ? max(0, seconds) : 0)
                self.updateMediaDuration()
                self.updateNowPlaying(periodic: true)
                self.onPlaybackChanged?(false)
            }
        }
        statusObserver = engine.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isPlaying = self.engine.timeControlStatus == .playing
                self.isLoading = self.playbackRequested && (self.engine.timeControlStatus == .waitingToPlayAtSpecifiedRate || self.isResolvingSource || self.pendingResumePosition != nil)
                self.onPlaybackChanged?(true)
                self.updateNowPlaying()
                self.recordPlaybackEvent("time-control")
                if self.isPlaying {
                    self.sourceWatchdog?.cancel()
                    if self.sourceURLs.indices.contains(self.sourceIndex), let host = self.sourceURLs[self.sourceIndex].host {
                        self.lastWorkingMediaHost = host
                    }
                }
                else if self.playbackRequested, !self.isInterrupted, self.engine.timeControlStatus == .waitingToPlayAtSpecifiedRate,
                        let item = self.engine.currentItem {
                    self.startSourceWatchdog(generation: self.sourceGeneration, item: ObjectIdentifier(item))
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] notification in
            let identifier = (notification.object as? AVPlayerItem).map(ObjectIdentifier.init)
            Task { @MainActor [weak self] in
                guard let self, let current = self.engine.currentItem, ObjectIdentifier(current) == identifier else { return }
                self.recordPlaybackEvent("item-ended")
                guard self.playbackRequested,
                      self.pendingResumePosition.map({ $0 >= self.duration }) ?? true else { return }
                if self.repeatMode == .one { self.seek(to: 0) }
                else { self.advance(automatically: true) }
            }
        }
        failureObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] notification in
            let identifier = (notification.object as? AVPlayerItem).map(ObjectIdentifier.init)
            Task { @MainActor [weak self] in
                guard let self, let item = self.engine.currentItem, ObjectIdentifier(item) == identifier else { return }
                self.recordPlaybackEvent("item-failed-to-end")
                self.advanceSource(failedItem: ObjectIdentifier(item))
            }
        }
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.didBecomeInactiveNotification, object: nil, queue: .main) { [weak self] notification in
            let context = notification.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
            let source = context?.source.rawValue ?? -1
            let reason = context?.interruptionContext.map { Int($0.reason.rawValue) } ?? -1
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.shouldResume = self.playbackRequested
                self.isInterrupted = true; self.sourceWatchdog?.cancel()
                self.recordPlaybackEvent("audio-session-inactive source=\(source) reason=\(reason)")
                self.engine.pause()
                self.onPlaybackChanged?(true)
            }
        }
        resumptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.resumptionRecommendationNotification, object: nil, queue: .main) { [weak self] notification in
            let recommended = (notification.userInfo?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext)?.recommendation == .shouldResume
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.recordPlaybackEvent(recommended ? "resume-recommended" : "resume-not-recommended")
                guard recommended, self.shouldResume else { return }
                self.shouldResume = false
                self.isInterrupted = false
                do {
                    try AVAudioSession.sharedInstance().setActive(true)
                    self.onPlaybackChanged?(true)
                    if self.pendingResumePosition != nil { self.isLoading = true; return }
                    self.engine.play()
                }
                catch { self.fail(error.localizedDescription) }
            }
        }
        stalledObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.playbackStalledNotification, object: nil, queue: .main) { [weak self] notification in
            let identifier = (notification.object as? AVPlayerItem).map(ObjectIdentifier.init)
            Task { @MainActor [weak self] in
                guard let self, let current = self.engine.currentItem, ObjectIdentifier(current) == identifier else { return }
                self.recordPlaybackEvent("item-stalled")
            }
        }
        errorLogObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.newErrorLogEntryNotification, object: nil, queue: .main) { [weak self] notification in
            let item = notification.object as? AVPlayerItem
            let identifier = item.map(ObjectIdentifier.init)
            let code = item?.errorLog()?.events.last?.errorStatusCode ?? 0
            Task { @MainActor [weak self] in
                guard let self, let current = self.engine.currentItem, ObjectIdentifier(current) == identifier else { return }
                self.recordPlaybackEvent("media-error code=\(code)")
            }
        }
        configureRemoteCommands()
    }

    isolated deinit {
        sourceWatchdog?.cancel()
        if let timeObserver { engine.removeTimeObserver(timeObserver) }
        if let lyricBoundaryObserver { engine.removeTimeObserver(lyricBoundaryObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        if let resumptionObserver { NotificationCenter.default.removeObserver(resumptionObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        if let stalledObserver { NotificationCenter.default.removeObserver(stalledObserver) }
        if let errorLogObserver { NotificationCenter.default.removeObserver(errorLogObserver) }
        for (command, target) in remoteTargets { command.removeTarget(target) }
    }

    func prepare(_ track: Track, context: [Track], bookmark: PlaybackBookmark? = nil) {
        sourceGeneration = UUID(); sourceWatchdog?.cancel(); sourceURLs = []; sourceIndex = 0
        playbackRequested = bookmark == nil; shouldResume = false; isResolvingSource = playbackRequested; isInterrupted = false
        engine.pause()
        engine.replaceCurrentItem(with: nil)
        itemObserver = nil
        currentTrack = track
        actualQuality = nil; qualityLabel = track.demoResource == nil ? "正在获取音源" : "本机音频"
        seekingTo = nil; pendingResumePosition = nil
        if !context.isEmpty { queue = context }
        if !queue.contains(where: { $0.id == track.id }) { queue.append(track) }
        duration = bookmark?.duration ?? track.duration
        let savedPosition = bookmark?.position ?? 0
        position = duration > 0 ? min(savedPosition, duration) : savedPosition
        lyrics = []; errorMessage = nil; isPlaying = false; isLoading = playbackRequested
        if bookmark != nil, track.demoResource == nil { qualityLabel = "待播放" }
        updateNowPlaying()
        onPlaybackChanged?(true)
        recordPlaybackEvent("track-prepared")
    }
    func load(url: URL) throws {
        try load(urls: [url])
    }
    func load(urls: [URL]) throws {
        try configureSources(urls, resumeAt: position)
        actualQuality = nil
        qualityLabel = urls.first?.isFileURL == true ? "本机音频" : "在线音频"
    }
    func load(stream: StreamResponse) throws {
        try configureSources(stream.urls ?? [stream.url], resumeAt: position,
                             keepPrimary: stream.resolvedQuality?.requiresInspection == true)
        actualQuality = stream.resolvedQuality
        qualityLabel = stream.quality
    }
    /// Replaces only the media source. Playback intent is read now, so a pause
    /// pressed while a quality request was in flight remains a pause.
    func replaceStream(_ stream: StreamResponse) throws {
        guard currentTrack != nil else { return }
        let mediaTime = engine.currentItem?.currentTime().seconds
        let current = mediaTime.flatMap { $0.isFinite ? max(0, $0) : nil } ?? position
        let resumeAt = pendingResumePosition ?? current
        try configureSources(stream.urls ?? [stream.url], resumeAt: resumeAt,
                             keepPrimary: stream.resolvedQuality?.requiresInspection == true)
        actualQuality = stream.resolvedQuality
        qualityLabel = stream.quality
    }
    private func configureSources(_ urls: [URL], resumeAt: Double, keepPrimary: Bool = false) throws {
        var seen: Set<URL> = []
        var candidates = urls.filter { ($0.isFileURL || $0.scheme == "https") && seen.insert($0).inserted }
        // Consecutive songs often share the same CDN. Keep using a host which
        // just played on this connection when the service offers it again.
        if !keepPrimary, let lastWorkingMediaHost,
           let index = candidates.firstIndex(where: { $0.host == lastWorkingMediaHost }), index > 0 {
            candidates.insert(candidates.remove(at: index), at: 0)
        }
        candidates = Array(candidates.prefix(8))
        guard let first = candidates.first else { throw MusicError.message("QQ 音乐未返回有效的安全音源。") }
        let session = AVAudioSession.sharedInstance()
        // Let music coexist with audio from other windows and immersive apps.
        // System interruptions (calls, closing the window, etc.) still take priority.
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setIsNowPlayingCandidate(true)
        if playbackRequested, !isInterrupted { try session.setActive(true) }
        sourceURLs = candidates; sourceIndex = 0; isResolvingSource = false
        installSource(first, resumeAt: resumeAt)
    }
    private func installSource(_ url: URL, resumeAt: Double) {
        sourceGeneration = UUID(); sourceWatchdog?.cancel()
        let generation = sourceGeneration
        errorMessage = nil; isLoading = playbackRequested
        // MP4 containers already carry sample timing. Progressive formats can
        // scan the entire track for an index, so defer that until a nonzero seek.
        let hasTimingTable = ["m4a", "mp4", "mov"].contains(url.pathExtension.lowercased())
        buildsSeekIndex = !url.isFileURL && !hasTimingTable && resumeAt > 0
        usesPreciseTiming = url.isFileURL || hasTimingTable || buildsSeekIndex
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: usesPreciseTiming])
        let item = AVPlayerItem(asset: asset)
        seekingTo = nil
        itemObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let failed = item.status == .failed
            let identifier = ObjectIdentifier(item)
            Task { @MainActor [weak self] in
                guard let self, generation == self.sourceGeneration,
                      let current = self.engine.currentItem, ObjectIdentifier(current) == identifier else { return }
                if failed {
                    self.advanceSource(failedItem: identifier)
                } else {
                    self.updateMediaDuration()
                    self.performPendingSeek(generation: generation, item: current)
                }
            }
        }
        // A running AVPlayer keeps its rate when replacing the item. Pause
        // until the preserved seek finishes to avoid a burst from the start.
        engine.pause()
        engine.replaceCurrentItem(with: item)
        updateLyricBoundaries()
        recordPlaybackEvent("source-installed")
        if resumeAt > 0 {
            seekBeforePlayback(to: resumeAt, generation: generation, item: item)
        } else {
            pendingResumePosition = nil
            playInstalledSource(generation: generation, item: item)
        }
        updateNowPlaying()
    }

    private func updateMediaDuration() {
        // An unindexed VBR stream can report an estimate based on the first
        // frames. Keep the catalogue's duration until the precise item is ready.
        guard usesPreciseTiming || duration <= 0,
              let value = engine.currentItem?.duration.seconds, value.isFinite, value > 0 else { return }
        duration = value
    }
    private func seekBeforePlayback(to target: Double, generation: UUID, item: AVPlayerItem) {
        pendingResumePosition = target
        position = target
        // Keep old audio silent while resolving a tap or a new point on the slider.
        engine.pause()
        isPlaying = false
        isLoading = wantsPlayback
        if wantsPlayback { startSourceWatchdog(generation: generation, item: ObjectIdentifier(item)) }
        performPendingSeek(generation: generation, item: item)
    }

    private func performPendingSeek(generation: UUID, item: AVPlayerItem) {
        guard seekingTo == nil, let requested = pendingResumePosition, item.status == .readyToPlay else { return }
        let mediaDuration = item.duration.seconds
        let target = mediaDuration.isFinite && mediaDuration > 0 ? min(mediaDuration, requested) : requested
        // Issue one native seek at a time. New user input updates the desired position.
        // A superseded completion will chase the latest target before playback can resume.
        seekingTo = target
        pendingResumePosition = target
        let identifier = ObjectIdentifier(item)
        let stamp = CMTime(seconds: target, preferredTimescale: 1_000_000)
        item.seek(to: stamp, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor [weak self] in
                guard let self, self.sourceGeneration == generation, self.seekingTo == target,
                      let current = self.engine.currentItem, ObjectIdentifier(current) == identifier else { return }
                self.seekingTo = nil
                guard self.pendingResumePosition == target else {
                    self.performPendingSeek(generation: generation, item: current)
                    return
                }
                guard finished else {
                    self.advanceSource(failedItem: identifier)
                    return
                }
                let actual = current.currentTime().seconds
                self.pendingResumePosition = nil
                if actual.isFinite { self.position = max(0, actual) }
                self.isLoading = self.wantsPlayback
                self.playInstalledSource(generation: generation, item: current)
                self.updateNowPlaying()
                self.onPlaybackChanged?(true)
            }
        }
    }

    private func playInstalledSource(generation: UUID, item: AVPlayerItem) {
        guard playbackRequested, !isInterrupted else { return }
        engine.play()
        startSourceWatchdog(generation: generation, item: ObjectIdentifier(item))
    }
    private func startSourceWatchdog(generation: UUID, item: ObjectIdentifier) {
        sourceWatchdog?.cancel()
        let timeout: Duration = isPreparingSeekIndex ? .seconds(30) : .seconds(12)
        sourceWatchdog = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: timeout) } catch { return }
            guard let self, !Task.isCancelled, generation == self.sourceGeneration,
                  self.playbackRequested, !self.isInterrupted, !self.isPlaying else { return }
            self.recordPlaybackEvent("source-timeout")
            self.advanceSource(failedItem: item)
        }
    }
    private func advanceSource(failedItem: ObjectIdentifier) {
        guard let current = engine.currentItem, ObjectIdentifier(current) == failedItem else { return }
        recordPlaybackEvent("source-fallback")
        if sourceIndex + 1 < sourceURLs.count {
            sourceIndex += 1
            installSource(sourceURLs[sourceIndex], resumeAt: pendingResumePosition ?? position)
        } else {
            fail("暂时无法连接可用的 QQ 音乐音频线路，请检查网络后重试。")
        }
    }
    func fail(_ message: String) {
        recordPlaybackEvent("playback-failed")
        sourceWatchdog?.cancel(); isResolvingSource = false
        errorMessage = message; isLoading = false; isPlaying = false; playbackRequested = false; engine.pause()
        updateNowPlaying()
        onPlaybackChanged?(true)
    }
    func togglePlayback() {
        guard currentTrack != nil else { return }
        recordPlaybackEvent("user-toggle")
        if playbackRequested && !isInterrupted {
            pausePlayback()
        } else {
            resumePlayback()
        }
    }
    func pausePlayback() {
        playbackRequested = false; shouldResume = false; sourceWatchdog?.cancel()
        engine.pause(); isPlaying = false; isLoading = false
        if pendingResumePosition == nil, let now = engine.currentItem?.currentTime().seconds, now.isFinite {
            position = max(0, now)
        }
        updateNowPlaying()
        onPlaybackChanged?(true)
    }
    @discardableResult func resumePlayback() -> Task<Void, Never>? {
        guard let currentTrack else { return nil }
        if duration > 0, position >= duration, pendingResumePosition == nil {
            // Playing again at the end of a stopped queue restarts the last item.
            seek(to: 0)
        }
        playbackRequested = true; shouldResume = false; isInterrupted = false
        onPlaybackChanged?(true)
        if isResolvingSource { isLoading = true; return nil }
        if errorMessage != nil || engine.currentItem == nil || engine.currentItem?.status == .failed {
            isResolvingSource = true; isLoading = true
            return onReload?(currentTrack)
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true); isInterrupted = false
            if pendingResumePosition != nil, let item = engine.currentItem {
                isLoading = true
                startSourceWatchdog(generation: sourceGeneration, item: ObjectIdentifier(item))
                return nil
            }
            engine.play()
            if let item = engine.currentItem { startSourceWatchdog(generation: sourceGeneration, item: ObjectIdentifier(item)) }
        }
        catch { fail(error.localizedDescription) }
        return nil
    }
    @discardableResult func next() -> Task<Void, Never>? { advance(automatically: false) }

    @discardableResult func previous() -> Task<Void, Never>? {
        if position > 3 { seek(to: 0); return nil }
        guard let currentTrack, let index = queue.firstIndex(where: { $0.id == currentTrack.id }) else { return nil }
        return onSelect?(queue[(index - 1 + queue.count) % queue.count])
    }
    @discardableResult private func advance(automatically: Bool) -> Task<Void, Never>? {
        guard let currentTrack, let index = queue.firstIndex(where: { $0.id == currentTrack.id }) else { return nil }
        if shuffle, let next = queue.filter({ $0.id != currentTrack.id }).randomElement() { return onSelect?(next) }
        if index + 1 < queue.count { return onSelect?(queue[index + 1]) }
        if repeatMode == .all || !automatically { return onSelect?(queue[0]) }
        position = duration
        pausePlayback()
        return nil
    }
    func seek(to seconds: Double) {
        guard seconds.isFinite, currentTrack != nil else { return }
        let mediaDuration = engine.currentItem?.duration.seconds
        let limit = usesPreciseTiming
            ? mediaDuration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? duration : duration
        let target = limit > 0 ? min(max(0, seconds), limit) : max(0, seconds)
        if let item = engine.currentItem, !isResolvingSource {
            if target > 0, !usesPreciseTiming, sourceURLs.indices.contains(sourceIndex) {
                installSource(sourceURLs[sourceIndex], resumeAt: target)
            } else {
                seekBeforePlayback(to: target, generation: sourceGeneration, item: item)
            }
        } else {
            // A restored or still loading track has no media clock yet.
            position = target
        }
        updateNowPlaying()
        onPlaybackChanged?(true)
    }
    func enqueue(_ track: Track) {
        guard !queue.contains(where: { $0.id == track.id }) else { return }
        queue.append(track)
        onPlaybackChanged?(true)
    }
    func playQueued(_ track: Track) { _ = onSelect?(track) }
    func removeFromQueue(id: String) {
        queue.removeAll { $0.id == id }
        onPlaybackChanged?(true)
        if currentTrack?.id == id { if let next = queue.first { _ = onSelect?(next) } else { stop() } }
    }
    func stop() {
        recordPlaybackEvent("playback-stopped")
        sourceWatchdog?.cancel(); sourceGeneration = UUID(); sourceURLs = []; isResolvingSource = false
        playbackRequested = false; shouldResume = false; isInterrupted = false
        engine.pause(); engine.replaceCurrentItem(with: nil); currentTrack = nil
        actualQuality = nil; qualityLabel = "音质"; seekingTo = nil; pendingResumePosition = nil
        queue = []; lyrics = []; position = 0; duration = 0; isPlaying = false; isLoading = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        onPlaybackChanged?(true)
    }
    /// Bounded local diagnostics; never record names, identifiers, URLs or credentials.
    private func recordPlaybackEvent(_ event: String) {
#if DEBUG
        let line = "\(Date().ISO8601Format()) \(event) \(playbackDiagnosticSummary)"
        diagnosticEvents.append(line)
        if diagnosticEvents.count > 160 { diagnosticEvents.removeFirst(diagnosticEvents.count - 160) }
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data(diagnosticEvents.joined(separator: "\n").utf8).write(to: folder.appendingPathComponent("playback-events.txt"), options: .atomic)
#endif
    }
    private func updateNowPlaying(periodic: Bool = false) {
        guard let track = currentTrack else { return }
        // Control Center extrapolates elapsed time from the published playback rate.
        let now = ContinuousClock.now
        if periodic, let lastSystemClockUpdate, now - lastSystemClockUpdate < .seconds(15) { return }
        lastSystemClockUpdate = now
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist, MPMediaItemPropertyAlbumTitle: track.album,
            MPMediaItemPropertyPlaybackDuration: duration, MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0]
    }
    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        remoteTargets.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayback() }; return .success
        }))
        remoteTargets.append((center.playCommand, center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resumePlayback() }; return .success
        }))
        remoteTargets.append((center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pausePlayback() }; return .success
        }))
        remoteTargets.append((center.nextTrackCommand, center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.next() }; return .success
        }))
        remoteTargets.append((center.previousTrackCommand, center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previous() }; return .success
        }))
        remoteTargets.append((center.changePlaybackPositionCommand, center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor [weak self] in self?.seek(to: position) }; return .success
        }))
    }
}
