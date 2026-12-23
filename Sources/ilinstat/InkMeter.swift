import AppKit

/// Resolve the typeface only on a settings change. Each letter has a fixed
/// slot covering every available weight, plus a 1 pt gap to the next letter.
struct InkMeter {
    let width: CGFloat
    private let faces: [CGPath]
    private let lightAlpha: CGFloat

    init(label: String, font: NSFont) {
        let letters = Array(label.utf16)
        func outlines(_ face: NSFont) -> [CGPath]? {
            var glyphs = [CGGlyph](repeating: 0, count: letters.count)
            guard CTFontGetGlyphsForCharacters(face, letters, &glyphs, letters.count) else { return nil }
            let paths = glyphs.compactMap { CTFontCreatePathForGlyph(face, $0, nil) }
            return paths.count == letters.count ? paths : nil
        }
        let weights: [NSFont.Weight] = [.thin, .regular, .medium, .semibold, .bold, .heavy, .black]
        var fonts: [NSFont] = []
        for weight in weights {
            let descriptor = NSFontDescriptor(fontAttributes: [
                .family: font.familyName ?? font.fontName,
                .traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue]
            ])
            guard let match = NSFont(descriptor: descriptor, size: font.pointSize),
                  match.familyName == font.familyName,
                  match.fontDescriptor.symbolicTraits.contains(.condensed) ==
                    font.fontDescriptor.symbolicTraits.contains(.condensed),
                  !fonts.contains(match) else { continue }
            fonts.append(match)
        }
        var rows = fonts.compactMap(outlines)
        if rows.isEmpty, let fallback = outlines(font) ?? outlines(NSFont.systemFont(ofSize: 12)) {
            rows.append(fallback)
        }
        // Some families offer just one face. Build a heavy endpoint from
        // its own outlines so the meter still works in those families.
        let stroke: CGFloat = rows.count == 1 ? 1.35 : rows.count <= 3 ? 0.55 : 0
        lightAlpha = stroke > 0 ? 0.67 : 1
        let slots = letters.indices.map { i in
            (rows.map { $0[i].boundingBoxOfPath.width }.max() ?? 0) + stroke
        }
        width = ceil(slots.reduce(0, +) + CGFloat(max(0, slots.count - 1)))
        var shapes = rows.map { row -> CGPath in
            let path = CGMutablePath()
            let bounds = row.reduce(CGRect.null) { $0.union($1.boundingBoxOfPath) }
            var x: CGFloat = 0
            for (slot, letter) in zip(slots, row) {
                let dx = x + slot / 2 - letter.boundingBoxOfPath.midX
                path.addPath(letter, transform: .init(translationX: dx, y: -bounds.midY))
                x += slot + 1
            }
            return path
        }
        if stroke > 0, let last = shapes.last {
            for size in shapes.count == 1 ? [stroke / 2, stroke] : [stroke] {
                let outline = last.copy(strokingWithWidth: size, lineCap: .round, lineJoin: .round, miterLimit: 1)
                shapes.append(last.union(outline))
            }
        }
        faces = shapes
    }

    func draw(value: Int, in frame: CGRect, context: CGContext, ink: CGColor = CGColor(gray: 0, alpha: 1)) {
        guard !faces.isEmpty else { return }
        let fraction = CGFloat(min(max(value, 0), 100)) / 100
        // Keep a trace of the next face at idle for legible hairlines on 1x displays.
        let position = (0.05 + 0.95 * fraction) * CGFloat(faces.count - 1)
        let index = Int(position)
        let blend = position - CGFloat(index)
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: frame)
        context.translateBy(x: frame.minX, y: frame.midY)
        context.setFillColor(ink)
        context.setAlpha(lightAlpha + (1 - lightAlpha) * fraction)
        if blend > 0 {
            // Interpolate only the two adjacent weights, in isolation from
            // other items and the backdrop behind the menu bar.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.setBlendMode(.plusLighter)
            context.setAlpha(blend)
            context.addPath(faces[index + 1])
            context.fillPath()
            context.setAlpha(1 - blend)
        }
        context.addPath(faces[index])
        context.fillPath()
        if blend > 0 { context.endTransparencyLayer() }
    }
}
