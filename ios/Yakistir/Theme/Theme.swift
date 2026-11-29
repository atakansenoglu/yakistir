import SwiftUI
import UIKit

/// Colours for the whole app. Every screen reads them from the environment (`\.theme`).
struct Theme: Equatable {
    let background: Color
    let surface: Color
    let accent: Color
    let text: Color
    /// Text on top of an accent fill.
    let onAccent: Color
}

enum AppTheme: String, CaseIterable, Identifiable {
    case pink, blue

    static let storageKey = "appTheme"
    static let `default` = AppTheme.pink

    var id: String { rawValue }
    var title: String { self == .pink ? "Pembe" : "Mavi" }

    var theme: Theme {
        switch self {
        case .pink:
            // Visible pastel pink in light mode; a deep, muted rose in dark mode.
            // Cards (surface) sit a step lighter than the background.
            Theme(background: Color(light: 0xFCE9F0, dark: 0x2B1E24),
                  surface: Color(light: 0xFFF5F8, dark: 0x3A2930),
                  accent: Color(light: 0xE58FAA, dark: 0xC9718E),
                  text: Color(light: 0x3A2E33, dark: 0xF3ECEF),
                  onAccent: Color(light: 0x3A2E33, dark: 0x1E1418))
        case .blue:
            // Same idea in blue: tinted background, lighter cards.
            Theme(background: Color(light: 0xE8F1FA, dark: 0x1C2530),
                  surface: Color(light: 0xF5F9FD, dark: 0x27323F),
                  accent: Color(light: 0x6FA3D6, dark: 0x5587BB),
                  text: Color(light: 0x2B333B, dark: 0xECF1F6),
                  onAccent: Color(light: 0x2B333B, dark: 0x111820))
        }
    }
}

extension Color {
    /// A colour that follows light / dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.default.theme
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension View {
    /// Applies the theme to a subtree: environment, tint and text colour.
    func themed(_ theme: Theme) -> some View {
        environment(\.theme, theme)
            .tint(theme.accent)
            .foregroundStyle(theme.text)
    }

    /// Screen background (also behind lists and forms) and navigation bar colour.
    func themedScreen() -> some View {
        modifier(ThemedScreen())
    }
}

private struct ThemedScreen: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(theme.background.ignoresSafeArea())
            .toolbarBackground(theme.background, for: .navigationBar)
    }
}

/// Filled accent button with readable dark text on the pastel accent.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    var cornerRadius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(theme.onAccent)
            .padding(.vertical, 14)
            .padding(.horizontal, 20)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(theme.accent.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4))
            )
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static func primary(cornerRadius: CGFloat) -> PrimaryButtonStyle { PrimaryButtonStyle(cornerRadius: cornerRadius) }
}
