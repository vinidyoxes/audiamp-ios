import SwiftUI
import UIKit

struct PlaybackTimeline: View {
    @ObservedObject var audio: AudioPlayer
    let skipInterval: Int
    let compact: Bool
    @GestureState private var scrub: Scrub? = nil
    @State private var ticks = UISelectionFeedbackGenerator()

    private var duration: Double { audio.duration }
    private var elapsed: Double { scrub?.target ?? audio.currentTime }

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
                let span = scrub?.span ?? duration
                let start = max(0, min(elapsed - span / 2, duration - span))
                let progress = span > 0 ? min(1, max(0, (elapsed - start) / span)) : 0
                WaveformTrack(progress: progress, windowStart: start, span: span, zoomed: scrub != nil)
                    .contentShape(Rectangle())
                    .gesture(scrubbing(width: width))
            }
            .frame(height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Posição na faixa")
            .accessibilityHint("Segure e arraste para ajustar. Deslize para cima ou para baixo para saltar o intervalo configurado.")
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
                if scrub != nil {
                    Text("Ajuste fino")
                        .font(.caption.bold())
                        .foregroundStyle(AudiampTheme.accent)
                    Spacer()
                }
                Text(duration > 0 ? "−" + formatTime(remaining) : "–:––")
                    .foregroundStyle(AudiampTheme.secondaryText)
            }
            .font(.footnote.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.65)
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
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.top, compact ? 0 : 8)
            }
        }
    }

    private func scrubbing(width: CGFloat) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($scrub) { phase, state, _ in
                guard duration > 0, case .second(true, let drag) = phase else { return }
                if state == nil {
                    state = Scrub(origin: audio.currentTime, duration: duration)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    ticks.prepare()
                }
                guard let drag, var session = state else { return }
                if session.move(drag.translation, width: width) {
                    ticks.selectionChanged()
                    ticks.prepare()
                }
                state = session
            }
            .onEnded { phase in
                guard case .second(true, let drag?) = phase, var session = scrub else { return }
                _ = session.move(drag.translation, width: width)
                if session.target != session.origin {
                    audio.seek(session.target)
                }
            }
    }
}

// The finger anchors to the current position, wherever the hold starts.
private struct Scrub {
    let origin: Double
    let duration: Double
    var span: Double { min(60, duration / 4) }
    var target: Double
    private var lastTick: Double

    init(origin: Double, duration: Double) {
        self.duration = duration
        self.origin = min(duration, max(0, origin))
        target = self.origin
        lastTick = self.origin
    }

    mutating func move(_ translation: CGSize, width: CGFloat) -> Bool {
        let x = translation.width
        guard abs(x) > abs(translation.height) else {
            target = origin
            return false
        }
        let distance = max(0, abs(x) - 5)
        let delta = Double(distance / width) * span
        target = min(duration, max(0, origin + (x < 0 ? -delta : delta)))
        guard abs(target - lastTick) >= span / 24 else { return false }
        lastTick = target
        return true
    }
}

// A fixed decorative envelope keeps scrubbing immediate even for multi-hour files.
private struct WaveformTrack: View {
    let progress: Double
    let windowStart: Double
    let span: Double
    let zoomed: Bool
    private static let bars: [CGFloat] = [
        7, 17, 14, 15, 22, 23, 23, 22, 20, 18, 23, 13, 14, 11, 12, 20,
        18, 18, 20, 24, 21, 25, 16, 19, 16, 19, 13, 15, 12, 13, 18, 23,
        20, 22, 21, 17, 25, 16, 17, 14, 12, 15, 18, 15, 18, 23, 18, 26,
        19, 17, 21, 18, 17, 12, 11, 13, 22, 16, 22, 21, 20, 25, 21, 19
    ]

    var body: some View {
        Canvas { context, size in
            let step = size.width / (zoomed ? 40 : CGFloat(Self.bars.count))
            let cursor = min(size.width - 1.5, max(1.5, CGFloat(progress) * size.width))
            let muted = Color(red: 0.28, green: 0.265, blue: 0.31)
            let shift = zoomed && span > 0 ? CGFloat(windowStart / span) * 40 : 0
            for index in 0..<(zoomed ? 41 : Self.bars.count) {
                let height = Self.bars[(index + Int(shift)) % Self.bars.count] * (zoomed ? 1.4 : 1)
                let x = (CGFloat(index) + 0.5 - shift.truncatingRemainder(dividingBy: 1)) * step
                let rect = CGRect(x: x - 1, y: (size.height - height) / 2, width: 2, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1),
                             with: .color(x < cursor ? AudiampTheme.accent : muted))
            }
            let height: CGFloat = zoomed ? 42 : 31
            let thumb = CGRect(x: cursor - 1.5, y: (size.height - height) / 2, width: 3, height: height)
            context.fill(Path(roundedRect: thumb, cornerRadius: 1.5),
                         with: .color(Color(red: 1, green: 0.88, blue: 0.80)))
        }
        .clipped()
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
