import SwiftUI

enum DownieTheme {
    static let appBackground = LinearGradient(
        colors: [
            Color(red: 0.94, green: 0.97, blue: 1.0),
            Color(red: 0.87, green: 0.92, blue: 0.98),
            Color(red: 0.78, green: 0.86, blue: 0.96)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.47, green: 0.74, blue: 1.0),
            Color(red: 0.12, green: 0.43, blue: 0.84),
            Color(red: 0.06, green: 0.12, blue: 0.21)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let panelGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.92),
            Color(red: 0.90, green: 0.95, blue: 1.0).opacity(0.9)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let sidebarGradient = LinearGradient(
        colors: [
            Color.white.opacity(0.84),
            Color(red: 0.81, green: 0.90, blue: 0.98).opacity(0.88)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let rowSurface = Color.white.opacity(0.92)
    static let rowBorder = Color.white.opacity(0.74)
    static let accentStrong = Color(red: 0.06, green: 0.47, blue: 0.88)
    static let accentSoft = Color(red: 0.48, green: 0.90, blue: 1.0)
    static let shadow = Color.black.opacity(0.14)
}

struct DowniePanelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(DownieTheme.panelGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.72), lineWidth: 1)
            )
            .shadow(color: DownieTheme.shadow, radius: 18, y: 10)
    }
}

extension View {
    func downiePanelStyle() -> some View {
        modifier(DowniePanelStyle())
    }
}
