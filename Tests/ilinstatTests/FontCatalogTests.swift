import AppKit
import Testing
@testable import ilinstat

@MainActor
@Test func catalogUsesAvailableFamiliesAndKeepsPreferredOrder() throws {
    _ = NSApplication.shared
    let manager = NSFontManager.shared
    let installed = Set(manager.availableFontFamilies)
    let catalog = FontCatalog()
    let preferred = [
        "Avenir Next", "American Typewriter", "Andale Mono", "AppleGothic",
        "Comic Sans MS", "Courier New", "Futura", "Optima"
    ]
    let available = preferred.filter { installed.contains($0) }
    #expect(Array(catalog.latin.prefix(available.count)) == available)
    #expect(FontCatalog.displayName("AppleGothic") == "Apple Gothic")
    #expect(FontCatalog.displayName("Comic Sans MS") == "Comic Sans MS")
    for list in [catalog.latin, catalog.cjk] {
        #expect(!list.isEmpty)
        #expect(Set(list).count == list.count)
        #expect(Set(list).isSubset(of: installed))
    }
    if installed.contains("AppleGothic") { #expect(catalog.cjk.first == "AppleGothic") }
    #expect(!catalog.cjk.contains("Andale Mono"))
    for family in Set(catalog.latin + catalog.cjk) {
        let font = try #require(manager.font(withFamily: family, traits: [], weight: 5, size: 12))
        let coverage = font.coveredCharacterSet
        if catalog.latin.contains(family) {
            let supportsReadings = "CPU 100% RAM Warm".unicodeScalars.allSatisfy { coverage.contains($0) }
            #expect(supportsReadings, "Missing menu bar glyphs in \(family)")
        }
        if catalog.cjk.contains(family) {
            let supported = ["中文", "かな", "カナ", "한글"].contains { sample in
                sample.unicodeScalars.allSatisfy { coverage.contains($0) }
            }
            #expect(supported, "Missing CJK coverage in \(family)")
        }
    }
}
