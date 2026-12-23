import AppKit

/// A snapshot for the font picker. Store family names so reopening it can
/// reflect changes in Font Book without retaining every installed typeface.
@MainActor
struct FontCatalog {
    nonisolated static let favorites = [
        "Avenir Next", "American Typewriter", "Andale Mono", "AppleGothic",
        "Comic Sans MS", "Courier New", "Futura", "Optima"
    ]

    let latin: [String]
    let cjk: [String]

    nonisolated static func displayName(_ family: String) -> String {
        family == "AppleGothic" ? "Apple Gothic" : family
    }

    init() {
        let manager = NSFontManager.shared
        let alphabet = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789% ")
        let scripts = ["中文", "かな", "カナ", "한글"].map { CharacterSet(charactersIn: $0) }
        var latinFamilies = Set<String>()
        var cjkFamilies = Set<String>()
        for family in manager.availableFontFamilies where !family.hasPrefix(".") {
            guard let font = manager.font(withFamily: family, traits: [], weight: 5, size: 12),
                  font.familyName == family else { continue }
            // Measuring a sample string would also count glyphs from macOS fallback fonts.
            let coverage = font.coveredCharacterSet
            if coverage.isSuperset(of: alphabet) { latinFamilies.insert(family) }
            if scripts.contains(where: { coverage.isSuperset(of: $0) }) { cjkFamilies.insert(family) }
        }
        func ordered(_ families: Set<String>, first: [String]) -> [String] {
            first.filter { families.contains($0) } + families.subtracting(first).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
        }
        latin = ordered(latinFamilies, first: Self.favorites)
        cjk = ordered(cjkFamilies, first: Self.favorites + [
            "PingFang HK", "PingFang TC", "PingFang SC", "Hiragino Sans", "Apple SD Gothic Neo"
        ])
    }
}
