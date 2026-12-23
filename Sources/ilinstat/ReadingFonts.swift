import AppKit

/// Resolve a pair once per size and weight. A Latin font can itself contain Han
/// characters, so a single global font with a fallback list is insufficient.
@MainActor
final class ReadingFonts {
    private struct Face {
        let font: NSFont
        let characters: CharacterSet

        init?(_ family: String?, base: NSFont) {
            guard let family, !family.isEmpty else { return nil }
            let manager = NSFontManager.shared
            guard let font = manager.font(withFamily: family, traits: [],
                                          weight: manager.weight(of: base), size: base.pointSize),
                  font.familyName == family else { return nil }
            self.font = font
            characters = font.coveredCharacterSet
        }
    }

    private let selection: FontSelection
    private var cache: [NSFont: (latin: Face?, cjk: Face?)] = [:]
    var usesSystem: Bool { selection == FontSelection() }

    init(_ selection: FontSelection = FontSelection()) {
        self.selection = selection
    }

    private func faces(_ base: NSFont) -> (latin: Face?, cjk: Face?) {
        if let pair = cache[base] { return pair }
        let pair = (Face(selection.latin, base: base), Face(selection.cjk, base: base))
        cache[base] = pair
        return pair
    }

    static let menuBase = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    private(set) lazy var menuLatin: NSFont = {
        let base = Self.menuBase
        guard let latin = faces(base).latin else { return base }
        let height = ("CPU RAM 100%" as NSString).size(withAttributes: [.font: latin.font]).height
        guard height > 18 else { return latin.font }
        return NSFontManager.shared.convert(latin.font, toSize: floor(base.pointSize * 18 / height))
    }()

    // Split at extended grapheme boundaries. Keep flags, family emoji, keycaps
    // and other presentation sequences together for the system emoji fallback.
    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x11FF, 0x2E80...0x31FF, 0x3200...0x9FFF,
             0xA960...0xA97F, 0xAC00...0xD7FF, 0xF900...0xFAFF,
             0xFE10...0xFE1F, 0xFE30...0xFE4F, 0xFF01...0xFFDC,
             0x1AFF0...0x1B16F, 0x20000...0x323AF: true
        default: false
        }
    }

    func attributed(_ text: String, base: NSFont, maxWidth: CGFloat = .infinity,
                    maxHeight: CGFloat = .infinity) -> NSAttributedString {
        let pair = faces(base)
        let output = NSMutableAttributedString(string: text, attributes: [.font: base])
        var offset = 0
        for character in text {
            let scalars = character.unicodeScalars
            let first = scalars.first!
            let length = character.utf16.count
            defer { offset += length }
            guard !first.properties.isEmojiPresentation,
                  !scalars.contains(where: { $0.value == 0xFE0F || $0.value == 0x20E3 }) else { continue }
            let face = Self.isCJK(first) ? pair.cjk : pair.latin
            if let face, face.characters.contains(first) {
                output.addAttribute(.font, value: face.font, range: NSRange(location: offset, length: length))
            }
        }
        guard (maxWidth.isFinite || maxHeight.isFinite), !text.isEmpty else { return output }
        // Color emoji use discrete strikes. Recheck the actual result after scaling.
        for _ in 0..<4 {
            let size = output.size()
            let factor = min(maxWidth / max(1, size.width), maxHeight / max(1, size.height))
            guard factor < 1 else { break }
            output.enumerateAttribute(.font, in: NSRange(location: 0, length: output.length)) { value, range, _ in
                guard let font = value as? NSFont else { return }
                let smaller = NSFontManager.shared.convert(font, toSize: max(7, floor(font.pointSize * factor * 2) / 2))
                output.addAttribute(.font, value: smaller, range: range)
            }
        }
        return output
    }
}
