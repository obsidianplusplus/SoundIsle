import SwiftUI

/// Keep one paragraph so the system handles word wrapping and bidirectional shaping.
struct KaraokePhrase: View {
    let text: String
    let highlight: LyricHighlight
    let playing: Color
    let pending: Color
    let reduceMotion: Bool

    var body: some View {
        let boundary = text.index(text.startIndex, offsetBy: highlight.completed,
                                  limitedBy: text.endIndex) ?? text.endIndex
        let sung = Text(verbatim: String(text[..<boundary])).foregroundStyle(playing)
        let remaining = text[boundary...]
        if let progress = highlight.currentProgress, let letter = remaining.first {
            let current = Text(verbatim: String(letter)).foregroundStyle(playing).customAttribute(CurrentGrapheme())
            let upcoming = Text(verbatim: String(remaining.dropFirst())).foregroundStyle(pending)
            Text("\(sung)\(current)\(upcoming)")
                .textRenderer(KaraokeFill(progress: progress, playing: playing, pending: pending, reduceMotion: reduceMotion))
        } else {
            let upcoming = Text(verbatim: String(remaining)).foregroundStyle(pending)
            Text("\(sung)\(upcoming)")
        }
    }
}

private struct CurrentGrapheme: TextAttribute {}

private struct KaraokeFill: TextRenderer {
    let progress: Double
    let playing: Color
    let pending: Color
    let reduceMotion: Bool

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                guard run[CurrentGrapheme.self] != nil, !reduceMotion else {
                    context.draw(run)
                    continue
                }
                let rect = run.typographicBounds.rect
                let rtl = run.layoutDirection == .rightToLeft
                let width = rect.width
                let feather = min(8, width * 0.35)
                let offset = (width + feather) * progress - feather
                let start = rtl ? rect.maxX - offset : rect.minX + offset
                let end = rtl ? start - feather : start + feather
                var glyph = context
                glyph.clipToLayer { mask in mask.draw(run) }
                glyph.fill(Path(rect.insetBy(dx: -6, dy: -6)), with: .linearGradient(
                    Gradient(colors: [playing, pending]),
                    startPoint: CGPoint(x: start, y: rect.midY), endPoint: CGPoint(x: end, y: rect.midY)
                ))
            }
        }
    }
}
