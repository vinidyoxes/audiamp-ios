import SwiftUI

enum AudiampTheme {
    static let background = Color(red: 0.035, green: 0.035, blue: 0.045)
    static let elevated = Color(red: 0.075, green: 0.075, blue: 0.09)
    static let surface = Color(red: 0.11, green: 0.11, blue: 0.13)
    static let accent = Color(red: 1.0, green: 0.36, blue: 0.12)
    static let accentSoft = Color(red: 1.0, green: 0.55, blue: 0.20)
    static let secondaryText = Color.white.opacity(0.56)
    static let separator = Color.white.opacity(0.08)
}

struct AudiampCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(AudiampTheme.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.055), lineWidth: 1)
            }
    }
}

extension View {
    func audiampCard() -> some View { modifier(AudiampCard()) }
}
