import Foundation

nonisolated struct WidgetLyricColors: Equatable, Sendable {
    let playing: Int
    let inactive: Int

    private static var defaults: UserDefaults? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "SoundIsleWidgetGroup") as? String else { return nil }
        return UserDefaults(suiteName: group)
    }

    static func read() -> Self? {
        guard let stored = defaults?.array(forKey: "widget.lyricColors") as? [Int], stored.count == 2 else { return nil }
        return Self(playing: stored[0], inactive: stored[1])
    }

    func saveIfChanged() -> Bool {
        guard self != Self.read(), let defaults = Self.defaults else { return false }
        defaults.set([playing, inactive], forKey: "widget.lyricColors")
        return true
    }
}
