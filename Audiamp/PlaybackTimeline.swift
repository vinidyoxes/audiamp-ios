import SwiftUI

struct PlaybackTimeline: View {
    @ObservedObject var audio: AudioPlayer
    let skipInterval: Int
    @GestureState private var previewFraction: Double? = nil

    private var duration: Double { audio.duration }
    private var elapsed: Double {
        if let previewFraction { return previewFraction * duration }
        return audio.currentTime
    }

    private var remaining: Double { max(0, duration - elapsed) }

    private var estimate: String {
        let seconds = remaining / Double(audio.speed)
        if seconds <= 0 { return "Fim do audiobook" }
        if seconds < 60 { return "Falta menos de 1 min nesta velocidade" }
        let minutes = Int(seconds / 60)
        let time: String
        if minutes < 60 {
            time = "\(minutes) min"
        } else if minutes.isMultiple(of: 60) {
            time = "\(minutes / 60)h"
        } else {
            time = "\(minutes / 60)h \(minutes % 60)min"
        }
        let verb = minutes == 1 || minutes == 60 ? "Falta" : "Faltam"
        return "\(verb) \(time) nesta velocidade"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geometry in
                let width = max(1, geometry.size.width)
                let progress = duration > 0 ? min(1, max(0, elapsed / duration)) : 0
                WaveformTrack(progress: progress)
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        guard duration > 0 else { return }
                        audio.seek(fraction(at: location.x, width: width) * duration)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .updating($previewFraction) { value, fraction, _ in
                                guard duration > 0, abs(value.translation.width) > abs(value.translation.height) else { return }
                                fraction = self.fraction(at: value.location.x, width: width)
                            }
                            .onEnded { value in
                                guard duration > 0, abs(value.translation.width) > abs(value.translation.height) else { return }
                                audio.seek(fraction(at: value.location.x, width: width) * duration)
                            }
                    )
            }
            .frame(height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Posição na faixa")
            .accessibilityValue("\(formatTime(elapsed)) de \(formatTime(duration))")
            .accessibilityAdjustableAction { direction in
                guard duration > 0 else { return }
                switch direction {
                case .increment: audio.skip(Double(skipInterval))
                case .decrement: audio.skip(-Double(skipInterval))
                @unknown default: break
                }
            }
            .disabled(duration <= 0)

            HStack {
                Text(formatTime(elapsed)).fontWeight(.bold)
                Spacer()
                Text(duration > 0 ? "−" + formatTime(remaining) : "–:––")
                    .foregroundStyle(AudiampTheme.secondaryText)
            }
            .font(.footnote.weight(.semibold).monospacedDigit())
            .accessibilityHidden(true)

            if audio.kind == .audiobook {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.caption.bold())
                        .foregroundStyle(AudiampTheme.accent)
                    Text(duration > 0 ? estimate : "Calculando tempo restante…")
                        .foregroundStyle(AudiampTheme.secondaryText)
                }
                .font(.footnote.weight(.medium))
                .padding(.top, 8)
            }
        }
    }

    private func fraction(at x: CGFloat, width: CGFloat) -> Double {
        Double(min(1, max(0, x / width)))
    }
}

// A fixed decorative envelope keeps scrubbing immediate even for multi-hour files.
private struct WaveformTrack: View {
    let progress: Double
    private static let bars: [CGFloat] = [
        7, 17, 14, 15, 22, 23, 23, 22, 20, 18, 23, 13, 14, 11, 12, 20,
        18, 18, 20, 24, 21, 25, 16, 19, 16, 19, 13, 15, 12, 13, 18, 23,
        20, 22, 21, 17, 25, 16, 17, 14, 12, 15, 18, 15, 18, 23, 18, 26,
        19, 17, 21, 18, 17, 12, 11, 13, 22, 16, 22, 21, 20, 25, 21, 19
    ]

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(Self.bars.count)
            let cursor = min(size.width - 1.5, max(1.5, CGFloat(progress) * size.width))
            let muted = Color(red: 0.28, green: 0.265, blue: 0.31)
            for (index, height) in Self.bars.enumerated() {
                let x = (CGFloat(index) + 0.5) * step
                let rect = CGRect(x: x - 1, y: (size.height - height) / 2, width: 2, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1),
                             with: .color(x < cursor ? AudiampTheme.accent : muted))
            }
            let thumb = CGRect(x: cursor - 1.5, y: (size.height - 31) / 2, width: 3, height: 31)
            context.fill(Path(roundedRect: thumb, cornerRadius: 1.5),
                         with: .color(Color(red: 1, green: 0.88, blue: 0.80)))
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "00:00" }
    let value = Int(max(0, seconds))
    if value >= 3600 {
        return String(format: "%d:%02d:%02d", value / 3600, (value / 60) % 60, value % 60)
    }
    return String(format: "%02d:%02d", value / 60, value % 60)
}
