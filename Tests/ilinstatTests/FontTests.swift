import AppKit
import Testing
@testable import ilinstat

@MainActor
private func family(_ text: NSAttributedString, _ fragment: String) -> String? {
    let range = (text.string as NSString).range(of: fragment)
    guard range.location != NSNotFound else { return nil }
    return (text.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)?.familyName
}

@MainActor
@Test func fontsFollowEachGraphemeAndFallbackIndependently() throws {
    _ = NSApplication.shared
    let catalog = FontCatalog()
    let latin = try #require(catalog.latin.first)
    let cjk = try #require(catalog.cjk.first { name in
        name != latin && NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: 13)?
            .coveredCharacterSet.isSuperset(of: CharacterSet(charactersIn: "中文")) == true
    })
    let base = NSFont.systemFont(ofSize: 13)
    let fonts = ReadingFonts(.init(latin: latin, cjk: cjk))
    let mixed = "hea緊 68% 中文かな한글 e\u{301} 👩🏽‍🍳🇭🇰1️⃣"
    let text = fonts.attributed(mixed, base: base)
    #expect(text.string == mixed)
    for part in ["hea", "68", "%", "e\u{301}"] {
        #expect(family(text, part) == latin)
    }
    let selected = try #require(NSFontManager.shared.font(withFamily: cjk, traits: [], weight: 5, size: 13))
    for part in ["緊", "中", "文", "か", "な", "한", "글"] {
        let covered = selected.coveredCharacterSet.contains(part.unicodeScalars.first!)
        #expect(family(text, part) == (covered ? cjk : base.familyName))
    }
    for emoji in ["👩🏽‍🍳", "🇭🇰", "1️⃣"] {
        let range = (mixed as NSString).range(of: emoji)
        for offset in range.location..<NSMaxRange(range) {
            let font = text.attribute(.font, at: offset, effectiveRange: nil) as? NSFont
            #expect(font == base)
        }
    }
    let absent = ReadingFonts(.init(latin: "missing-ilinstat", cjk: cjk)).attributed("CPU中文", base: base)
    #expect(family(absent, "CPU") == base.familyName)
    #expect(family(absent, "中") == cjk)
    let latinOnly = ReadingFonts(.init(latin: latin)).attributed("CPU中文", base: base)
    #expect(family(latinOnly, "CPU") == latin)
    #expect(family(latinOnly, "中") == base.familyName)
}

@MainActor
@Test func fontPickersPersistPreviewAndReset() throws {
    _ = NSApplication.shared
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    var prefs = Preferences(defaults: defaults)
    #expect(prefs.fonts == FontSelection())
    prefs.personality = .cat
    prefs.language = .traditional
    let settings = SettingsView(preferences: prefs) { prefs = $0; $0.save(to: defaults) }
    func picker(_ id: String) throws -> NSPopUpButton {
        try #require(settings.subviews.first { $0.identifier?.rawValue == id } as? NSPopUpButton)
    }
    func choose(_ picker: NSPopUpButton, _ i: Int) {
        picker.selectItem(at: i)
        _ = picker.sendAction(picker.action, to: picker.target)
    }
    let latin = try picker("latinFont")
    let cjk = try picker("cjkFont")
    let latinSample = try #require(settings.subviews.first { $0.identifier?.rawValue == "latinPreview" } as? NSTextField)
    let cjkSample = try #require(settings.subviews.first { $0.identifier?.rawValue == "cjkPreview" } as? NSTextField)
    #expect(latin.titleOfSelectedItem == "跟隨系統" && cjk.titleOfSelectedItem == "跟隨系統")
    let firstLatin = try #require(latin.item(at: 1)?.representedObject as? String)
    let firstCJK = try #require(cjk.item(at: 1)?.representedObject as? String)
    choose(latin, 1)
    choose(cjk, 1)
    #expect(family(latinSample.attributedStringValue, "CPU") == firstLatin)
    let sample = cjkSample.attributedStringValue
    #expect(["漢", "字", "か", "な", "한", "글"].contains { family(sample, $0) == firstCJK })
    #expect(Preferences(defaults: defaults).fonts == FontSelection(latin: firstLatin, cjk: firstCJK))
    choose(try picker("language"), 1)
    #expect(latin.selectedItem?.representedObject as? String == firstLatin)
    #expect(cjk.selectedItem?.representedObject as? String == firstCJK)
    #expect(latin.accessibilityLabel() == "Latin font")
    choose(latin, 0)
    #expect(Preferences(defaults: defaults).fonts == FontSelection(cjk: firstCJK))
    choose(cjk, 0)
    #expect(Preferences(defaults: defaults).fonts == FontSelection())
    #expect(prefs.personality == .cat)
}

@MainActor
@Test func preferredFontsFitMenusAndMixedDashboard() throws {
    _ = NSApplication.shared
    let catalog = FontCatalog()
    let cjk = try #require(catalog.cjk.first)
    let labels = ThermalLabels(["hea緊", "中文 🌪️", "MEOWWW!", String(repeating: "🔥", count: 10)])
    for familyName in FontCatalog.favorites where catalog.latin.contains(familyName) {
        let fonts = ReadingFonts(.init(latin: familyName, cjk: cjk))
        #expect(fonts.menuLatin.familyName == familyName)
        for compact in [false, true] {
            let format = MenuBarFormat(language: .traditional, compact: compact, labels: labels)
            for state in ThermalLabels.states {
                for percent in [nil, 1, 8, 68, 88, 99, 100] {
                    let title = format.attributedTitle(cpu: percent, ram: 100, thermal: state, graphics: nil, fonts: fonts)
                    #expect(title.string == format.title(cpu: percent, ram: 100, thermal: state))
                    let width = MenuBarFormat.width(image: nil, title: title)
                    #expect(width - ceil(title.size().width) == 12)
                    #expect(title.size().height <= 22)
                }
            }
        }
        let view = DashboardView(options: NSMenu(), language: .english, thermal: .nominal, labels: labels, fonts: fonts) {}
        let gb: UInt64 = 1_073_741_824
        view.update(cpu: CPUUsage(user: 90, system: 10, idle: 0),
                    ram: MemoryUsage(app: 125 * gb, wired: 128 * gb, compressed: 127 * gb, total: 512 * gb))
        let reading = ProcessReading(pid: 1234, name: "Music中文", value: 5.2)
        view.update(processes: ProcessRanking(cpu: [reading], ram: []))
        func fields(_ view: NSView) -> [NSTextField] {
            if view.isHidden { return [] }
            if let field = view as? NSTextField { return [field] }
            return view.subviews.flatMap { fields($0) }
        }
        let all = fields(view)
        let mixed = try #require(all.first { $0.stringValue == reading.name })
        #expect(family(mixed.attributedStringValue, "Music") == familyName)
        #expect(family(mixed.attributedStringValue, "中文") == cjk)
        let thermal = try #require(all.first { $0.identifier?.rawValue == "thermalState" })
        for state in ThermalLabels.states {
            view.update(thermal: state)
            #expect(thermal.intrinsicContentSize.width <= thermal.frame.width)
            #expect(thermal.accessibilityValue() == AppLanguage.english.thermalLabel(state))
        }
        for field in all where !field.stringValue.isEmpty {
            #expect(field.intrinsicContentSize.width <= field.frame.width + 1, "\(familyName) \(field.stringValue)")
        }
    }
}
