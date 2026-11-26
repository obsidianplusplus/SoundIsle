import SwiftUI

extension AppTheme {
    var title: String {
        switch self {
        case .mint: "薄荷绿"
        case .ocean: "海盐青"
        case .sky: "晴空蓝"
        case .violet: "暮光紫"
        case .rose: "蔷薇粉"
        case .amber: "琥珀金"
        case .coral: "珊瑚橙"
        case .pearl: "月光白"
        }
    }

    var accent: Color {
        switch self {
        case .mint: Color(red: 0.72, green: 0.95, blue: 0.57)
        case .ocean: Color(red: 0.40, green: 0.87, blue: 0.81)
        case .sky: Color(red: 0.56, green: 0.81, blue: 1.00)
        case .violet: Color(red: 0.79, green: 0.70, blue: 1.00)
        case .rose: Color(red: 1.00, green: 0.70, blue: 0.83)
        case .amber: Color(red: 1.00, green: 0.83, blue: 0.45)
        case .coral: Color(red: 1.00, green: 0.66, blue: 0.56)
        case .pearl: Color(red: 0.92, green: 0.94, blue: 0.98)
        }
    }

    var onAccent: Color {
        switch self {
        case .mint: Color(red: 0.10, green: 0.20, blue: 0.12)
        case .ocean: Color(red: 0.06, green: 0.19, blue: 0.18)
        case .sky: Color(red: 0.06, green: 0.17, blue: 0.25)
        case .violet: Color(red: 0.16, green: 0.10, blue: 0.25)
        case .rose: Color(red: 0.25, green: 0.09, blue: 0.15)
        case .amber: Color(red: 0.25, green: 0.16, blue: 0.05)
        case .coral: Color(red: 0.26, green: 0.10, blue: 0.06)
        case .pearl: Color(red: 0.12, green: 0.14, blue: 0.18)
        }
    }
}

private struct SoundIsleThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = .mint
}

extension EnvironmentValues {
    var soundIsleTheme: AppTheme {
        get { self[SoundIsleThemeKey.self] }
        set { self[SoundIsleThemeKey.self] = newValue }
    }
}

struct ThemePalettePicker: View {
    @Binding var selection: AppTheme

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(AppTheme.allCases) { option in
                Button {
                    selection = option
                } label: {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(option.accent)
                            if selection == option {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(option.onAccent)
                            }
                        }
                        .frame(width: 32, height: 32)
                        Text(option.title)
                            .font(.caption.weight(selection == option ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 86)
                    .background(selection == option ? option.accent.opacity(0.12) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 15))
                    .overlay {
                        RoundedRectangle(cornerRadius: 15)
                            .strokeBorder(selection == option ? option.accent.opacity(0.75) : .clear, lineWidth: 1.5)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 15))
                }
                .buttonStyle(.plain)
                .hoverEffect()
                .accessibilityLabel("主题颜色，\(option.title)")
                .accessibilityValue(selection == option ? "已选中" : "未选中")
                .accessibilityAddTraits(selection == option ? [.isSelected] : [])
                .accessibilityIdentifier("settings.theme.\(option.rawValue)")
            }
        }
        .padding(.vertical, 6)
    }
}

struct AccountAvatar: View {
    @Environment(\.soundIsleTheme) private var theme
    var url: URL?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle().fill(theme.accent.opacity(0.12))
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
                .frame(width: size, height: size)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: "person.fill")
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(theme.accent)
    }
}
