import SwiftUI

enum AudiampTheme {
    static let background = Color(red: 0.063, green: 0.063, blue: 0.075)
    static let elevated = Color(red: 0.083, green: 0.079, blue: 0.09)
    static let surface = Color(red: 0.11, green: 0.105, blue: 0.125)
    static let accent = Color(red: 1, green: 0.59, blue: 0.36)
    static let accentSurface = Color(red: 0.22, green: 0.15, blue: 0.12)
    static let secondaryText = Color(red: 0.71, green: 0.70, blue: 0.74)
    static let separator = Color.white.opacity(0.12)
    static let playerBackground = LinearGradient(
        stops: [
            .init(color: Color(red: 0.132, green: 0.10, blue: 0.13), location: 0),
            .init(color: background, location: 0.64)
        ],
        startPoint: .top, endPoint: .bottom
    )
}

struct WaveMark: View {
    private let heights: [CGFloat] = [6, 13, 19, 12, 6]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(heights.indices, id: \.self) { index in
                Capsule().frame(width: 2, height: heights[index])
            }
        }
        .accessibilityHidden(true)
    }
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
