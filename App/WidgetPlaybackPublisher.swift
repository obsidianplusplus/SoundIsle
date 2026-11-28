import Foundation
import WidgetKit

@MainActor
final class WidgetPlaybackPublisher {
    private var lastSnapshot: WidgetPlaybackSnapshot?

    func update(title: String, artist: String, position: Double, duration: Double, isPlaying: Bool) {
        let now = Date()
        let duration = duration.isFinite ? max(0, duration) : 0
        let position = position.isFinite ? max(0, min(position, duration > 0 ? duration : position)) : 0
        let snapshot = WidgetPlaybackSnapshot(title: title, artist: artist, position: position, duration: duration,
                                              isPlaying: isPlaying, updatedAt: now)
        var needsReload = true
        if let previous = lastSnapshot {
            let elapsed = now.timeIntervalSince(previous.updatedAt)
            let expected = previous.position + (previous.isPlaying ? max(0, elapsed) : 0)
            let sameClock = abs(expected - position) < (isPlaying ? 1.5 : 0.05)
            if title == previous.title, artist == previous.artist, abs(duration - previous.duration) < 0.5,
               isPlaying == previous.isPlaying, sameClock {
                // The widget animates its own clock. Persist a recent position for a later restart.
                guard isPlaying, elapsed >= 15 else { return }
                needsReload = false
            }
        }
        guard snapshot.save() else { return }
        lastSnapshot = snapshot
        if needsReload { WidgetCenter.shared.reloadAllTimelines() }
    }

    func clear() {
        WidgetPlaybackSnapshot.clear()
        lastSnapshot = nil
        WidgetCenter.shared.reloadAllTimelines()
    }
}
