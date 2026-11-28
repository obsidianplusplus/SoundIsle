import Foundation
import SwiftUI
import WidgetKit

@MainActor
final class WidgetPlaybackPublisher {
    private var lastLyricsRevision: UInt64?
    private var displayedLyrics: [WidgetLyricLine] = []
    private var lastSnapshot: WidgetPlaybackSnapshot?

    func update(title: String, artist: String, position: Double, duration: Double, isPlaying: Bool,
                lyrics: [LyricLine], lyricsRevision: UInt64) {
        let now = Date()
        let duration = duration.isFinite ? max(0, duration) : 0
        let position = position.isFinite ? max(0, min(position, duration > 0 ? duration : position)) : 0
        let lyricsChanged = lyricsRevision != lastLyricsRevision
        if lyricsChanged {
            displayedLyrics = lyrics.compactMap { line in
                guard line.time.isFinite, line.time >= 0, !line.text.isEmpty else { return nil }
                return WidgetLyricLine(time: line.time, text: line.text)
            }
        }
        var needsReload = true
        if let previous = lastSnapshot {
            let elapsed = now.timeIntervalSince(previous.updatedAt)
            let expected = previous.position + (previous.isPlaying ? max(0, elapsed) : 0)
            let sameClock = abs(expected - position) < (isPlaying ? 1.5 : 0.05)
            if !lyricsChanged, title == previous.title, artist == previous.artist, abs(duration - previous.duration) < 0.5,
               isPlaying == previous.isPlaying, sameClock {
                // The widget animates its own clock. Persist a recent position for a later restart.
                guard isPlaying, elapsed >= 15 else { return }
                needsReload = false
            }
        }
        let snapshot = WidgetPlaybackSnapshot(title: title, artist: artist, position: position, duration: duration,
                                              isPlaying: isPlaying, updatedAt: now, lyrics: displayedLyrics)
        guard snapshot.save() else { return }
        lastLyricsRevision = lyricsRevision
        lastSnapshot = snapshot
        if needsReload { WidgetCenter.shared.reloadAllTimelines() }
    }

    func clear() {
        WidgetPlaybackSnapshot.clear()
        lastSnapshot = nil
        lastLyricsRevision = nil
        displayedLyrics = []
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct WidgetLyricColorSync: ViewModifier {
    @Environment(\.self) private var environment
    private var preferences = LyricColorPreferences()

    func body(content: Content) -> some View {
        let palette = preferences.palette
        let colors = WidgetLyricColors(playing: rgb(palette.playing), inactive: rgb(palette.inactive))
        content.task(id: colors) {
            // Coalesce the intermediate values produced by dragging a color picker.
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if colors.saveIfChanged() { WidgetCenter.shared.reloadTimelines(ofKind: "SoundIsleLyrics") }
        }
    }

    private func rgb(_ color: Color) -> Int {
        let resolved = color.resolve(in: environment)
        func byte(_ value: Float) -> Int { Int((max(0, min(value, 1)) * 255).rounded()) }
        return byte(resolved.red) << 16 | byte(resolved.green) << 8 | byte(resolved.blue)
    }
}
