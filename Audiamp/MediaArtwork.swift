import SwiftUI
import UIKit

struct MediaArtwork: View {
    let title: String
    let kind: MediaKind
    let size: CGFloat
    var artworkURL: URL? = nil

    @State private var cover: UIImage?

    private var initials: String {
        let words = title.split(whereSeparator: { $0.isWhitespace })
        guard let first = words.first?.first else { return "" }
        var letters = String(first)
        if words.count > 1, let last = words.last?.first { letters.append(last) }
        return letters.uppercased()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.083)
        ZStack {
            if let cover {
                AudiampTheme.surface
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFit()
            } else {
                record
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color(red: 1, green: 0.66, blue: 0.57)
                .opacity(cover == nil ? 0.32 : 0.14), lineWidth: 1)
        }
        .accessibilityHidden(true)
        .task(id: artworkURL) {
            cover = nil
            guard let artworkURL else { return }
            let pixels: CGFloat = size < 100 ? 200 : 1200
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let original = UIImage(contentsOfFile: artworkURL.path) else { return nil }
                return original.preparingThumbnail(of: CGSize(width: pixels, height: pixels)) ?? original
            }.value
            if !Task.isCancelled { cover = image }
        }
    }

    private var record: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.45, green: 0.19, blue: 0.23),
                    Color(red: 0.16, green: 0.095, blue: 0.15),
                    Color(red: 0.11, green: 0.085, blue: 0.12)
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Canvas { context, bounds in
                let side = bounds.width
                let center = CGPoint(x: side / 2, y: side / 2)
                let peach = Color(red: 1, green: 0.69, blue: 0.57)
                let scale = max(0.55, side / 338)
                for index in 0..<8 {
                    let inset = side * (0.03 + CGFloat(index) * 0.0237)
                    let ring = CGRect(origin: .zero, size: bounds).insetBy(dx: inset, dy: inset)
                    context.stroke(Path(ellipseIn: ring),
                                   with: .color(peach.opacity(index.isMultiple(of: 2) ? 0.12 : 0.24)),
                                   lineWidth: 0.9 * scale)
                }

                func arc(_ start: Double, _ end: Double, opacity: Double) {
                    var path = Path()
                    path.addArc(center: center, radius: side * 0.403, startAngle: .degrees(start),
                                endAngle: .degrees(end), clockwise: false)
                    context.stroke(path, with: .color(peach.opacity(opacity)),
                                   style: StrokeStyle(lineWidth: 1.45 * scale, lineCap: .round))
                }
                arc(-130, -35.5, opacity: 0.77)
                arc(78, 125, opacity: 0.36)
                let dot = CGRect(x: side * 0.818, y: side * 0.256, width: side * 0.021, height: side * 0.021)
                context.fill(Path(ellipseIn: dot), with: .color(peach))
            }
            Circle()
                .fill(Color(red: 0.78, green: 0.38, blue: 0.38).opacity(0.16))
                .overlay { Circle().stroke(Color(red: 0.92, green: 0.54, blue: 0.44).opacity(0.6)) }
                .frame(width: size * 0.536, height: size * 0.536)
            Group {
                if initials.isEmpty {
                    Image(systemName: kind.icon)
                } else {
                    Text(verbatim: initials).tracking(-size * 0.01)
                }
            }
            .font(.system(size: size * 0.196, weight: .heavy))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size * 0.45)
        }
    }
}
