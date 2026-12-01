import SwiftUI

/// The "PIXEL LIFT" wordmark from the sign-in mockup, drawn as pixel cells so
/// it stays sharp at any size: "PIXEL" in white over "LIFT" in blue, each
/// word with a larger first letter and a dark outline. VoiceOver reads
/// "PixelLift".
struct PixelWordmark: View {
    var height: CGFloat = 96

    var body: some View {
        Canvas { context, size in
            let layout = Self.layout
            let unit = min(size.width / layout.width, size.height / layout.height)
            let origin = CGPoint(x: (size.width - layout.width * unit) / 2,
                                 y: (size.height - layout.height * unit) / 2)
            // Outline first, then the fill, so neighbouring cells never cover a fill.
            for pass in 0..<2 {
                for cell in layout.cells {
                    var r = CGRect(x: origin.x + cell.rect.minX * unit, y: origin.y + cell.rect.minY * unit,
                                   width: cell.rect.width * unit, height: cell.rect.height * unit)
                    if pass == 0 {
                        r = r.insetBy(dx: -unit * 0.35 * cell.scale, dy: -unit * 0.35 * cell.scale)
                        context.fill(Path(r), with: .color(Self.outline))
                    } else {
                        context.fill(Path(r), with: .color(cell.color))
                    }
                }
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("PixelLift")
        .accessibilityAddTraits(.isHeader)
    }

    static let white = Palette.paleCyan.color
    // Athletic Blue (2026-12-01): "LIFT" in Vibrant Cyan.
    static let blue = Palette.vibrantCyan.color
    static let outline = Palette.deepBlue.color

    // MARK: - Layout

    struct Cell {
        let rect: CGRect // in cell units
        let color: Color
        let scale: CGFloat
    }

    struct Layout {
        let cells: [Cell]
        let width: CGFloat
        let height: CGFloat
    }

    /// 5x7 glyphs, one string per row, `#` = filled.
    static let glyphs: [Character: [String]] = [
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
        "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    ]

    /// Lays out one word: the first letter at `bigScale`, the rest at 1,
    /// bottoms aligned on `baseline`. Returns the cells and the right edge.
    static func word(_ text: String, x: CGFloat, baseline: CGFloat, color: Color,
                     bigScale: CGFloat = 1.6, gap: CGFloat = 1.2) -> ([Cell], CGFloat) {
        var cells: [Cell] = []
        var cursor = x
        for (i, ch) in text.enumerated() {
            guard let rows = glyphs[ch] else { continue }
            let s: CGFloat = i == 0 ? bigScale : 1
            let top = baseline - 7 * s
            for (r, row) in rows.enumerated() {
                for (c, bit) in row.enumerated() where bit == "#" {
                    cells.append(Cell(rect: CGRect(x: cursor + CGFloat(c) * s, y: top + CGFloat(r) * s, width: s, height: s),
                                      color: color, scale: s))
                }
            }
            cursor += 5 * s + gap
        }
        return (cells, cursor - gap)
    }

    /// "PIXEL" on top, "LIFT" below and shifted right, as in the mockup.
    static let layout: Layout = {
        let pad: CGFloat = 0.6 // room for the outline
        let line1Baseline = pad + 7 * 1.6
        let (top, topRight) = word("PIXEL", x: pad, baseline: line1Baseline, color: white)
        let line2Baseline = line1Baseline + 1.6 + 7 * 1.6
        let (bottom, bottomRight) = word("LIFT", x: pad + 5.5, baseline: line2Baseline, color: blue)
        return Layout(cells: top + bottom, width: max(topRight, bottomRight) + pad, height: line2Baseline + pad)
    }()
}

#Preview {
    PixelWordmark()
        .padding()
        .background(Palette.deepBlue.color)
}
