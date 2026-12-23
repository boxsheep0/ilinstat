import AppKit
import Testing
@testable import ilinstat

@Test func preferenceDefaultsAndPersistence() throws {
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    var model = Preferences(defaults: defaults)
    #expect(model.language == .system)
    #expect(!model.compactMenuBar)
    #expect(model.intervals == PollIntervals(cpu: 2, ram: 5, processes: 2))
    model.language = .simplified
    model.compactMenuBar = true
    model.intervals = PollIntervals(cpu: 1, ram: 60, processes: 15)
    model.save(to: defaults)
    let reopened = try #require(UserDefaults(suiteName: name))
    #expect(Preferences(defaults: reopened) == model)
    defaults.set(-2, forKey: "cpuSeconds")
    defaults.set(0, forKey: "ramSeconds")
    defaults.set("xx", forKey: "language")
    let corrected = Preferences(defaults: defaults)
    #expect(corrected.intervals == PollIntervals(cpu: 2, ram: 5, processes: 15))
    #expect(corrected.language == .system)
}

@MainActor
@Test func changingLanguageRelabelsControlsAndPreservesIntervals() throws {
    _ = NSApplication.shared
    var model = Preferences()
    let view = SettingsView(preferences: model) { model = $0 }
    let controls = view.subviews.compactMap { $0 as? NSPopUpButton }
    try #require(controls.count == 4)
    let compact = try #require(view.subviews.compactMap { $0 as? NSSwitch }.first)
    #expect(compact.state == .off)
    compact.state = .on
    _ = compact.sendAction(compact.action, to: compact.target)
    func choose(_ index: Int, _ position: Int) {
        let picker = controls[index]
        picker.selectItem(at: position)
        _ = picker.sendAction(picker.action, to: picker.target)
    }
    choose(1, 0)
    choose(2, 4)
    choose(3, 7)
    for (index, language) in AppLanguage.allCases.enumerated() {
        choose(0, index)
        let text = language.resolved()
        #expect(model.language == language)
        #expect(model.compactMenuBar && compact.state == .on)
        #expect(compact.accessibilityLabel() == text.compactMenuBar)
        #expect(controls[0].titleOfSelectedItem == text.name(of: language))
        #expect(controls[1].titleOfSelectedItem == text.seconds(1))
        #expect(controls[2].titleOfSelectedItem == text.seconds(10))
        #expect(controls[3].titleOfSelectedItem == text.seconds(60))
        #expect(model.intervals == PollIntervals(cpu: 1, ram: 10, processes: 60))
        let labels = view.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
        #expect(labels.contains(text.settings) && labels.contains(text.processes))
        #expect(labels.contains(text.compactMenuBar))
    }
    compact.state = .off
    _ = compact.sendAction(compact.action, to: compact.target)
    #expect(!model.compactMenuBar)
}
