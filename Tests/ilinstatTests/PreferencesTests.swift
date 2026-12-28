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
    #expect(!model.meterAccents)
    #expect(model.cpuStyle == .percentage && model.ramStyle == .percentage)
    #expect(!model.thermalIcon)
    #expect(model.intervals == PollIntervals(cpu: 2, ram: 5, processes: 2))
    #expect(model.processLimits == ProcessLimits(cpu: 5, ram: 5))
    model.language = .simplified
    model.compactMenuBar = true
    model.meterAccents = true
    model.cpuStyle = .ring
    model.ramStyle = .horizontalBar
    model.thermalIcon = true
    model.intervals = PollIntervals(cpu: 1, ram: 60, processes: 15)
    model.processLimits = ProcessLimits(cpu: 7, ram: 10)
    model.save(to: defaults)
    let reopened = try #require(UserDefaults(suiteName: name))
    #expect(Preferences(defaults: reopened) == model)
    defaults.set(-2, forKey: "cpuSeconds")
    defaults.set(0, forKey: "ramSeconds")
    defaults.set("xx", forKey: "language")
    defaults.set("bad style", forKey: "cpuStyle")
    defaults.set("invalid", forKey: "thermalIcon")
    defaults.set(4, forKey: "cpuProcessLimit")
    let corrected = Preferences(defaults: defaults)
    #expect(corrected.processLimits == ProcessLimits(cpu: 5, ram: 10))
    defaults.set(11, forKey: "ramProcessLimit")
    #expect(Preferences(defaults: defaults).processLimits == ProcessLimits())
    #expect(corrected.intervals == PollIntervals(cpu: 2, ram: 5, processes: 15))
    #expect(corrected.language == .system)
    #expect(corrected.cpuStyle == .percentage && corrected.ramStyle == .horizontalBar)
    #expect(!corrected.thermalIcon)
}

@Test func existingPreferencesKeepLabelsAndIntervals() throws {
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set("traditional", forKey: "language")
    defaults.set(true, forKey: "compactMenuBar")
    defaults.set(30, forKey: "cpuSeconds")
    let model = Preferences(defaults: defaults)
    #expect(model.cpuStyle == .percentage && model.ramStyle == .percentage)
    #expect(!model.thermalIcon)
    #expect(model.language == .traditional && model.compactMenuBar)
    #expect(model.intervals == PollIntervals(cpu: 30, ram: 5, processes: 2))
    #expect(model.processLimits.cpu == 5 && model.processLimits.ram == 5)
}

@MainActor
@Test func changingLanguageRelabelsControlsAndPreservesIntervals() throws {
    _ = NSApplication.shared
    var model = Preferences()
    let view = SettingsView(preferences: model) { model = $0 }
    let controls = view.subviews.compactMap { $0 as? NSPopUpButton }
    func picker(_ id: String) throws -> NSPopUpButton {
        try #require(controls.first { $0.identifier?.rawValue == id })
    }
    let languagePicker = try picker("language")
    let cpu = try picker("cpuStyle")
    let ram = try picker("ramStyle")
    let thermal = try picker("thermalStyle")
    let cpuSeconds = try picker("cpuSeconds")
    let ramSeconds = try picker("ramSeconds")
    let processSeconds = try picker("processSeconds")
    let cpuLimit = try picker("cpuProcessLimit")
    let ramLimit = try picker("ramProcessLimit")
    #expect(cpuLimit.indexOfSelectedItem == 0 && ramLimit.indexOfSelectedItem == 0)
    #expect(cpu.indexOfSelectedItem == 0 && ram.indexOfSelectedItem == 0 && thermal.indexOfSelectedItem == 0)
    let compact = try #require(view.subviews.first { $0.identifier?.rawValue == "compactMenuBar" } as? NSSwitch)
    let accents = try #require(view.subviews.first { $0.identifier?.rawValue == "meterAccents" } as? NSSwitch)
    #expect(!accents.isEnabled)
    #expect(compact.state == .off)
    compact.state = .on
    _ = compact.sendAction(compact.action, to: compact.target)
    func choose(_ picker: NSPopUpButton, _ position: Int) {
        picker.selectItem(at: position)
        _ = picker.sendAction(picker.action, to: picker.target)
    }
    choose(cpuSeconds, 0)
    choose(ramSeconds, 4)
    choose(processSeconds, 7)
    for (index, count) in (5...10).enumerated() {
        choose(cpuLimit, index)
        #expect(model.processLimits == ProcessLimits(cpu: count, ram: 5))
    }
    choose(ramLimit, 2)
    for (index, style) in UsageStyle.allCases.enumerated() {
        choose(cpu, index)
        #expect(model.cpuStyle == style && model.ramStyle == .percentage)
        #expect(accents.isEnabled == (style != .percentage))
        #expect(cpu.item(at: index)?.image != nil && ram.item(at: index)?.image != nil)
    }
    accents.state = .on
    _ = accents.sendAction(accents.action, to: accents.target)
    #expect(model.meterAccents)
    choose(ram, 2)
    choose(thermal, 1)
    for (index, language) in AppLanguage.allCases.enumerated() {
        choose(languagePicker, index)
        let text = language.resolved()
        #expect(model.language == language)
        #expect(model.compactMenuBar && compact.state == .on)
        #expect(compact.accessibilityLabel() == text.compactMenuBar)
        #expect(languagePicker.titleOfSelectedItem == text.name(of: language))
        #expect(cpu.titleOfSelectedItem == text.usageStyle(.officeWorker))
        #expect(ram.titleOfSelectedItem == text.usageStyle(.verticalBar))
        #expect(thermal.titleOfSelectedItem == text.thermalIcon)
        #expect(model.cpuStyle == .officeWorker && model.ramStyle == .verticalBar)
        #expect(accents.accessibilityLabel() == text.meterAccents && accents.state == .on)
        #expect(cpu.itemTitles == UsageStyle.allCases.map(text.usageStyle))
        #expect(ram.itemTitles == cpu.itemTitles)
        #expect(model.thermalIcon)
        #expect(cpuSeconds.titleOfSelectedItem == text.seconds(1))
        #expect(ramSeconds.titleOfSelectedItem == text.seconds(10))
        #expect(processSeconds.titleOfSelectedItem == text.seconds(60))
        #expect(model.processLimits == ProcessLimits(cpu: 10, ram: 7))
        #expect(cpuLimit.accessibilityLabel() == text.cpuRanking)
        #expect(ramLimit.accessibilityLabel() == text.ramRanking)
        #expect(cpuLimit.itemTitles == (5...10).map(text.topProcesses))
        #expect(ramLimit.itemTitles == cpuLimit.itemTitles)
        #expect(cpuLimit.titleOfSelectedItem == (text == .english ? "Top 10" : "前 10 名"))
        #expect(ramLimit.titleOfSelectedItem == (text == .english ? "Top 7" : "前 7 名"))
        for control in [cpuLimit, ramLimit, cpuSeconds, ramSeconds, processSeconds] {
            #expect(view.bounds.contains(control.frame))
            #expect(control.intrinsicContentSize.width <= control.frame.width)
        }
        #expect(cpu.accessibilityLabel() != cpuSeconds.accessibilityLabel())
        #expect(ram.accessibilityLabel() != ramSeconds.accessibilityLabel())
        #expect(model.intervals == PollIntervals(cpu: 1, ram: 10, processes: 60))
        let labels = view.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
        #expect(labels.contains(text.settings) && labels.contains(text.processes))
        #expect(labels.contains(text.compactMenuBar))
        #expect(labels.contains(text.text("Preview", "模擬負載", "模拟负载")) && labels.contains(text.thermal))
    }
    choose(thermal, 0)
    #expect(!model.thermalIcon)
    #expect(thermal.titleOfSelectedItem == model.language.thermalText)
    compact.state = .off
    _ = compact.sendAction(compact.action, to: compact.target)
    #expect(!model.compactMenuBar)
}
