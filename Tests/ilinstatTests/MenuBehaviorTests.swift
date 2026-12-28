import AppKit
import Testing
@testable import ilinstat

@Test func presetOfferIsFirstDashboardOnly() throws {
    let suite = "ilinstat-preset.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    for key in ["cpuSeconds", "language", "cpuStyle", "SUHasLaunchedBefore", "cupBest"] {
        defaults.set(1, forKey: key)
        #expect(!PresetWelcome.shouldOffer(in: defaults))
        defaults.removePersistentDomain(forName: suite)
    }
    #expect(PresetWelcome.shouldOffer(in: defaults))
    defaults.set(true, forKey: "SUHasLaunchedBefore")
    #expect(PresetWelcome.shouldOffer(in: defaults))
    PresetWelcome.dismiss(in: defaults)
    #expect(!PresetWelcome.shouldOffer(in: defaults))
}

@Test func menuVisibilityAndHistoryPreferencesPersist() throws {
    let suite = "ilinstat-visibility.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var prefs = Preferences(defaults: defaults)
    #expect(prefs.showCPU && prefs.showRAM && prefs.showThermal)
    #expect(prefs.groupByApp && !prefs.recordProcessHistory && !prefs.onlyWhenNeeded)
    prefs.showRAM = false
    prefs.showThermal = false
    prefs.onlyWhenNeeded = true
    prefs.groupByApp = false
    prefs.recordProcessHistory = true
    prefs.save(to: defaults)
    #expect(Preferences(defaults: defaults) == prefs)
    defaults.set(false, forKey: "showCPU")
    #expect(Preferences(defaults: defaults).showCPU)
    defaults.set(true, forKey: "showThermal")
    #expect(!Preferences(defaults: defaults).onlyWhenNeeded)
}

@Test func menuDemandRequiresSustainedRealReadings() {
    let start = DispatchTime.now()
    var demand = MenuDemand()
    func sample(_ value: Int?, _ t: Int) -> Bool {
        demand.observe(cpu: value, at: start + .seconds(t))
    }
    #expect(!sample(80, 0))
    #expect(!sample(79, 9))
    #expect(!sample(81, 10))
    #expect(!sample(95, 19))
    #expect(sample(80, 20))
    #expect(demand.expanded)
    #expect(!sample(60, 22))
    #expect(!sample(nil, 32))
    #expect(!sample(55, 38))
    #expect(!sample(61, 52))
    #expect(!sample(60, 53))
    #expect(!sample(57, 67))
    #expect(sample(60, 68))
    #expect(!demand.expanded)
    #expect(!sample(90, 70))
    #expect(sample(97, 130)) // One-minute polling.
    demand = MenuDemand()
    #expect(!demand.expanded)
}

@MainActor
@Test func menuSubsetsHaveOnlyRealGaps() {
    _ = NSApplication.shared
    let fonts = ReadingFonts()
    for mask in 1...7 {
        var prefs = Preferences()
        prefs.showCPU = mask & 1 != 0
        prefs.showRAM = mask & 2 != 0
        prefs.showThermal = mask & 4 != 0
        prefs.compactMenuBar = true
        let format = MenuBarFormat(language: .english, compact: true, showCPU: prefs.showCPU,
                                   showRAM: prefs.showRAM, showThermal: prefs.showThermal)
        let plain = format.attributedTitle(cpu: 11, ram: 42, thermal: .nominal, graphics: nil, fonts: fonts)
        let expected = [prefs.showCPU ? "11%" : nil, prefs.showRAM ? "42%" : nil, prefs.showThermal ? "Normal" : nil]
            .compactMap { $0 }.joined(separator: " ")
        #expect(plain.string == expected)
        #expect(plain.string == format.title(cpu: 11, ram: 42, thermal: .nominal))
        prefs.cpuStyle = .ring
        prefs.ramStyle = .verticalBar
        for icon in [true, false] {
            prefs.thermalIcon = icon
            let graphics = MenuBarGraphics(preferences: prefs, font: fonts.menuLatin)
            let image = graphics?.image(cpu: 11, ram: 42, thermal: .nominal)
            let text = format.attributedTitle(cpu: 11, ram: 42, thermal: .nominal, graphics: graphics, fonts: fonts)
            let width = MenuBarFormat.width(image: image, title: text, nativeGap: graphics?.nativeGap ?? 0)
            let meters = (prefs.showCPU ? 16 : 0) + (prefs.showRAM ? 8 : 0)
            let heat: CGFloat = prefs.showThermal ? (icon ? 19 : ceil(text.size().width)) : 0
            #expect(width == CGFloat(12 + meters + (mask.nonzeroBitCount - 1) * 8) + heat)
            #expect(text.string == (prefs.showThermal && !icon ? "Normal" : ""))
        }
        prefs.onlyWhenNeeded = true
        prefs.thermalIcon = false
        let cat = MenuBarGraphics(preferences: prefs, font: fonts.menuLatin)
        #expect(cat?.hasTitle == false)
        #expect(cat?.image(cpu: nil, ram: nil, thermal: .critical).size.width == 19)
        #expect(MenuBarGraphics(preferences: prefs, font: fonts.menuLatin, expanded: true) == nil)
    }
}

@MainActor
@Test func presetSelectionSkipsAndRetainsNonStyleSettings() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        var prefs = Preferences()
        prefs.language = language
        prefs.fonts = FontSelection(latin: "Futura")
        prefs.intervals.cpu = 30
        prefs.customThermal = ThermalLabels(["a", "b", "c", "d"])
        prefs.recordProcessHistory = true
        var choices: [Preferences?] = []
        let onboarding = PresetView(preferences: prefs) { choices.append($0) }
        let buttons = onboarding.subviews.compactMap { $0 as? NSButton }
        #expect(buttons.count == 4)
        for button in buttons { _ = button.sendAction(button.action, to: button.target) }
        #expect(choices.count == 4)
        #expect(choices.first == .some(nil))
        let classic = try #require(choices[1])
        let minimal = try #require(choices[2])
        let hk = try #require(choices[3])
        #expect(classic == prefs)
        #expect(minimal.cpuStyle == .ring && minimal.ramStyle == .verticalBar && minimal.thermalIcon)
        #expect(hk.cpuStyle == .officeWorker && hk.ramStyle == .overtime && hk.personality == .hongKong)
        #expect(!hk.thermalIcon && hk.compactMenuBar)
        #expect(hk.language == language && hk.customThermal == prefs.customThermal)
        #expect(hk.intervals == prefs.intervals && hk.recordProcessHistory && hk.fonts == prefs.fonts)
    }
}

@MainActor
@Test func settingsSimulatorOnlyChangesPreviewAndVisibilityNeverLosesEntry() throws {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.language = .english
    var saves = 0
    let view = SettingsView(preferences: prefs) { prefs = $0; saves += 1 }
    func toggle(_ id: String) throws -> NSSwitch {
        try #require(view.subviews.first { $0.identifier?.rawValue == id } as? NSSwitch)
    }
    let cpu = try toggle("showCPU")
    let ram = try toggle("showRAM")
    let thermal = try toggle("showThermal")
    let demand = try toggle("onlyWhenNeeded")
    let slider = try #require(view.subviews.compactMap { $0 as? NSSlider }.first)
    let preview = try #require(view.subviews.compactMap { $0 as? MenuPreview }.first)
    func send(_ control: NSControl) { _ = control.sendAction(control.action, to: control.target) }
    demand.state = .on
    send(demand)
    #expect(prefs.onlyWhenNeeded)
    for level in [0, 40, 79, 80, 100, 0] {
        slider.integerValue = level
        send(slider)
        let label = try #require(preview.accessibilityValue() as? String)
        #expect(level < 80 ? label == "Resting cat" : label.contains("\(level)%"))
    }
    #expect(saves == 1)
    cpu.state = .off
    send(cpu)
    ram.state = .off
    send(ram)
    #expect(!thermal.isEnabled && !demand.isEnabled && !prefs.onlyWhenNeeded)
    thermal.state = .off
    send(thermal)
    #expect(prefs.showThermal && thermal.state == .on)
    let preset = try #require(view.subviews.first { $0.identifier?.rawValue == "preset" } as? NSPopUpButton)
    preset.selectItem(at: 1)
    send(preset)
    #expect(prefs.cpuStyle == .ring && prefs.ramStyle == .verticalBar)
    #expect([cpu, ram, thermal].allSatisfy { $0.state == .on && $0.isEnabled })
    let page = try #require(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
    page.selectedSegment = 1
    send(page)
    let history = try toggle("recordProcessHistory")
    let grouped = try toggle("groupByApp")
    #expect(!history.isHidden && !grouped.isHidden && preset.isHidden)
    history.state = .on
    grouped.state = .off
    send(history)
    send(grouped)
    #expect(prefs.recordProcessHistory && !prefs.groupByApp)
}

@MainActor
@Test func settingsPageChangesOnShortScreensKeepTopAndResetScrolling() throws {
    _ = NSApplication.shared
    guard let screen = NSScreen.main, screen.visibleFrame.height >= 520 else { return }
    let settings = SettingsView(preferences: Preferences()) { _ in }
    let anchor = NSRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.minY + 511, width: 50, height: 22)
    let panel = MenuBarPanel(anchor: anchor, screen: screen, body: settings)
    defer { panel.close() }
    let pages = try #require(settings.subviews.compactMap { $0 as? NSSegmentedControl }.first)
    let scroll = try #require(settings.enclosingScrollView)
    let initial = panel.frame
    settings.scroll(NSPoint(x: 0, y: 140))
    #expect(scroll.contentView.bounds.minY > 0)
    for page in [1, 0] {
        pages.selectedSegment = page
        _ = pages.sendAction(pages.action, to: pages.target)
        #expect(panel.frame.maxY == initial.maxY)
        #expect(scroll.contentView.bounds.minY == 0)
        #expect(settings.frame.height == (page == 1 ? 490 : 740))
        #expect(panel.frame.height <= initial.height)
        for child in settings.subviews where !child.isHidden {
            #expect(settings.bounds.contains(child.frame))
        }
    }
    #expect(panel.frame == initial)
}
