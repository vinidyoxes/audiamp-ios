import SwiftUI
import UIKit

struct PlaybackTimeline: View {
    @ObservedObject var audio: AudioPlayer
    let skipInterval: Int
    let compact: Bool
    @State private var scrub: Scrub?
    @GestureState private var dragging = false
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
                WaveformTrack(elapsed: elapsed, duration: duration, zoomed: scrub != nil)
                    .contentShape(Rectangle())
                    .gesture(scrubbing(width: width))
                    .onChange(of: dragging) { active in
                        // Cancelled touches have no onEnded callback.
                        if !active { scrub = nil }
                    }
            }
            .frame(height: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Posição na faixa")
            .accessibilityHint("Arraste para ajustar. Deslize para cima ou para baixo para saltar o intervalo configurado.")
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
        DragGesture(minimumDistance: Scrub.threshold)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { drag in
                guard duration > 0 else { return }
                if scrub == nil {
                    guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    ticks.prepare()
                }
                var session = scrub ?? Scrub(origin: audio.currentTime, duration: duration)
                if session.move(drag.translation.width, width: width) {
                    ticks.selectionChanged()
                    ticks.prepare()
                }
                scrub = session
            }
            .onEnded { _ in
                // Commit exactly the displayed preview, ignoring lift-off drift.
                guard let session = scrub else { return }
                if session.target != session.origin {
                    audio.seek(session.target)
                }
                scrub = nil
            }
    }
}

// A small movement threshold ignores taps without delaying a deliberate drag.
private struct Scrub {
    static let threshold: CGFloat = 4
    let origin: Double
    let duration: Double
    static func fineSpan(_ duration: Double) -> Double { min(60, duration / 4) }
    var span: Double { Self.fineSpan(duration) }
    var target: Double
    private var lastTick: Double

    init(origin: Double, duration: Double) {
        self.duration = duration
        self.origin = min(duration, max(0, origin))
        target = self.origin
        lastTick = self.origin
    }

    mutating func move(_ x: CGFloat, width: CGFloat) -> Bool {
        let distance = max(0, abs(x) - Self.threshold)
        let delta = Double(distance / width) * span
        target = min(duration, max(0, origin + (x < 0 ? -delta : delta)))
        guard abs(target - lastTick) >= span / 24 else { return false }
        lastTick = target
        return true
    }
}

// A fixed decorative envelope keeps scrubbing immediate even for multi-hour files.
private struct WaveformTrack: View {
    let elapsed: Double
    let duration: Double
    let zoomed: Bool
    private static let bars: [CGFloat] = [
        7, 17, 14, 15, 22, 23, 23, 22, 20, 18, 23, 13, 14, 11, 12, 20,
        18, 18, 20, 24, 21, 25, 16, 19, 16, 19, 13, 15, 12, 13, 18, 23,
        20, 22, 21, 17, 25, 16, 17, 14, 12, 15, 18, 15, 18, 23, 18, 26,
        19, 17, 21, 18, 17, 12, 11, 13, 22, 16, 22, 21, 20, 25, 21, 19
    ]

    var body: some View {
        Canvas { context, size in
            let cursor = size.width / 2
            let muted = Color(red: 0.28, green: 0.265, blue: 0.31)
            // Keep each bar tied to the same instant at either zoom level.
            let secondsPerBar = max(0.001, Scrub.fineSpan(duration) / 40)
            let position = max(0, elapsed / secondsPerBar)
            let count = zoomed ? 40 : Self.bars.count
            let step = size.width / CGFloat(count)
            let first = max(0, Int(position) - count / 2)
            for index in first...(first + count) {
                guard Double(index) * secondsPerBar <= duration else { break }
                let height = Self.bars[index % Self.bars.count] * (zoomed ? 1.4 : 1)
                let x = cursor + CGFloat(Double(index) - position) * step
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
