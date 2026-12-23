import AppKit

private final class SettingPicker: NSPopUpButton {
    let caption = NSTextField(labelWithString: "")

    init(_ name: String) {
        super.init(frame: .zero, pullsDown: false)
        identifier = NSUserInterfaceItemIdentifier(name)
    }

    required init?(coder: NSCoder) { nil }

    func populate(_ label: String, section: String? = nil, choices: [String], selected: String) {
        caption.stringValue = label
        // CPU and RAM each occur twice. VoiceOver needs the section to distinguish them.
        setAccessibilityLabel(section.map { "\($0), \(label)" } ?? label)
        removeAllItems()
        addItems(withTitles: choices)
        selectItem(withTitle: selected)
    }
}

/// A single selection commits immediately. Done and Escape only dismiss the panel.
final class SettingsView: NSView {
    override var isFlipped: Bool { true }

    private var preferences: Preferences
    private let onChange: (Preferences) -> Void
    private let heading = NSTextField(labelWithString: "")
    private let displaySection = NSTextField(labelWithString: "")
    private let intervalSection = NSTextField(labelWithString: "")
    private let done = NSButton(title: "", target: nil, action: nil)
    private let language = SettingPicker("language")
    private let cpuStyle = SettingPicker("cpuStyle")
    private let ramStyle = SettingPicker("ramStyle")
    private let thermalStyle = SettingPicker("thermalStyle")
    private let compactLabel = NSTextField(labelWithString: "")
    private let compact = NSSwitch()
    private let pickers = [SettingPicker("cpuSeconds"), SettingPicker("ramSeconds"), SettingPicker("processSeconds")]
    private let keys: [WritableKeyPath<PollIntervals, Int>] = [\.cpu, \.ram, \.processes]

    init(preferences: Preferences, onChange: @escaping (Preferences) -> Void) {
        self.preferences = preferences
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 456))

        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 22, y: 19, width: 205, height: 24)
        addSubview(heading)
        done.usePanelStyle()
        done.frame = NSRect(x: bounds.width - 99, y: 13, width: 84, height: 36)
        done.keyEquivalent = "\r"
        done.target = self
        done.action = #selector(dismiss)
        addSubview(done)

        addPicker(language, y: 59)
        addSection(displaySection, y: 100, height: 188)
        addPicker(cpuStyle, y: 131)
        addPicker(ramStyle, y: 169)
        addPicker(thermalStyle, y: 207)

        compactLabel.frame = NSRect(x: 26, y: 250, width: 230, height: 20)
        compact.sizeToFit()
        compact.setFrameOrigin(NSPoint(x: bounds.width - 28 - compact.frame.width, y: 260 - compact.frame.height / 2))
        compact.state = preferences.compactMenuBar ? .on : .off
        compact.target = self
        compact.action = #selector(toggleCompact)
        addSubview(compactLabel)
        addSubview(compact)

        addSection(intervalSection, y: 298, height: 146)
        for (index, picker) in pickers.enumerated() {
            addPicker(picker, y: 329 + CGFloat(index) * 38)
        }
        localize()
    }

    required init?(coder: NSCoder) { nil }

    private func addSection(_ section: NSTextField, y: CGFloat, height: CGFloat) {
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: y, width: bounds.width - 2 * inset, height: height)))
        section.font = .systemFont(ofSize: 12, weight: .semibold)
        section.textColor = .labelColor
        section.frame = NSRect(x: 26, y: y + 10, width: 296, height: 19)
        addSubview(section)
    }

    private func addPicker(_ picker: SettingPicker, y: CGFloat) {
        picker.caption.frame = NSRect(x: 26, y: y + 5, width: 146, height: 20)
        picker.frame = NSRect(x: 183, y: y, width: 183, height: 30)
        if #available(macOS 26.0, *) { picker.borderShape = .capsule }
        picker.target = self
        picker.action = #selector(selected)
        addSubview(picker.caption)
        addSubview(picker)
    }

    func localize() {
        let text = preferences.language.resolved()
        heading.stringValue = text.settings
        compactLabel.stringValue = text.compactMenuBar
        compact.setAccessibilityLabel(text.compactMenuBar)
        done.title = text.done
        displaySection.stringValue = text.menuBar
        intervalSection.stringValue = text.intervals
        language.populate(text.language, choices: AppLanguage.allCases.map(text.name),
                          selected: text.name(of: preferences.language))
        let styles = UsageStyle.allCases.map(text.usageStyle)
        cpuStyle.populate("CPU", section: text.menuBar, choices: styles, selected: text.usageStyle(preferences.cpuStyle))
        ramStyle.populate("RAM", section: text.menuBar, choices: styles, selected: text.usageStyle(preferences.ramStyle))
        thermalStyle.populate(text.thermal, choices: [text.thermalText, text.thermalIcon],
                              selected: preferences.thermalIcon ? text.thermalIcon : text.thermalText)

        let captions = ["CPU", "RAM", text.processes]
        let choices = PollIntervals.choices.map(text.seconds)
        for (index, picker) in pickers.enumerated() {
            picker.populate(captions[index], section: text.intervals, choices: choices,
                            selected: text.seconds(preferences.intervals[keyPath: keys[index]]))
        }
    }

    @objc private func toggleCompact() {
        preferences.compactMenuBar = compact.state == .on
        onChange(preferences)
    }

    @objc private func selected(_ control: NSPopUpButton) {
        let index = control.indexOfSelectedItem
        guard index >= 0 else { return }
        if control === language {
            preferences.language = AppLanguage.allCases[index]
            localize()
        } else if control === cpuStyle {
            preferences.cpuStyle = UsageStyle.allCases[index]
        } else if control === ramStyle {
            preferences.ramStyle = UsageStyle.allCases[index]
        } else if control === thermalStyle {
            preferences.thermalIcon = index == 1
        } else if let row = pickers.firstIndex(where: { $0 === control }) {
            preferences.intervals[keyPath: keys[row]] = PollIntervals.choices[index]
        }
        onChange(preferences)
    }

    @objc private func dismiss() { window?.close() }
}
