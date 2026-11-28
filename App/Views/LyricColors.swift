import SwiftUI

struct LyricPalette {
    let inactive: Color
    let playing: Color
    let pending: Color
}

struct LyricColorPreferences: DynamicProperty {
    @Environment(\.self) private var environment
    @Environment(\.soundIsleTheme) private var theme
    @AppStorage("lyrics.inactiveRGB") var inactiveRGB = -1
    @AppStorage("lyrics.playingRGB") var playingRGB = -1
    @AppStorage("lyrics.pendingRGB") var pendingRGB = -1

    var palette: LyricPalette {
        LyricPalette(inactive: color(inactiveRGB, fallback: Color(white: 0.64)),
                     playing: color(playingRGB, fallback: theme.accent),
                     pending: color(pendingRGB, fallback: Color(white: 0.84)))
    }

    var hasCustomColors: Bool { inactiveRGB >= 0 || playingRGB >= 0 || pendingRGB >= 0 }

    func binding(_ storage: Binding<Int>, resolved colorPath: KeyPath<LyricPalette, Color>) -> Binding<Color> {
        Binding(get: { palette[keyPath: colorPath] }, set: { color in
            let resolved = color.resolve(in: environment)
            func channel(_ value: Float) -> Int {
                Int((min(1, max(0, value)) * 255).rounded())
            }
            storage.wrappedValue = channel(resolved.red) << 16 | channel(resolved.green) << 8 | channel(resolved.blue)
        })
    }

    private func color(_ rgb: Int, fallback: Color) -> Color {
        guard (0...0xFFFFFF).contains(rgb) else { return fallback }
        return Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                     green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

struct LyricColorsSection: View {
    private var preferences = LyricColorPreferences()

    var body: some View {
        Section("歌词颜色") {
            ColorPicker("未播放的歌词", selection: preferences.binding(preferences.$inactiveRGB, resolved: \.inactive), supportsOpacity: false)
                .accessibilityIdentifier("settings.lyrics.inactiveColor")
            ColorPicker("正在唱的歌词", selection: preferences.binding(preferences.$playingRGB, resolved: \.playing), supportsOpacity: false)
                .accessibilityIdentifier("settings.lyrics.playingColor")
            ColorPicker("当前句待唱的字", selection: preferences.binding(preferences.$pendingRGB, resolved: \.pending), supportsOpacity: false)
                .accessibilityIdentifier("settings.lyrics.pendingColor")
            if preferences.hasCustomColors {
                Button("恢复默认歌词颜色") {
                    preferences.inactiveRGB = -1
                    preferences.playingRGB = -1
                    preferences.pendingRGB = -1
                }
                .accessibilityIdentifier("settings.lyrics.resetColors")
            }
        }
    }
}
