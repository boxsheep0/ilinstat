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
        super.init(frame: NSRect(x: 0, y: 0, width: 336, height: 416))

        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 18, y: 17, width: 205, height: 24)
        addSubview(heading)
        done.frame = NSRect(x: 239, y: 11, width: 83, height: 34)
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        done.target = self
        done.action = #selector(dismiss)
        addSubview(done)

        addPicker(language, y: 51)
        addSection(displaySection, y: 89)
        addPicker(cpuStyle, y: 122)
        addPicker(ramStyle, y: 157)
        addPicker(thermalStyle, y: 192)

        compactLabel.frame = NSRect(x: 18, y: 232, width: 230, height: 20)
        compact.sizeToFit()
        compact.setFrameOrigin(NSPoint(x: 316 - compact.frame.width, y: 242 - compact.frame.height / 2))
        compact.state = preferences.compactMenuBar ? .on : .off
        compact.target = self
        compact.action = #selector(toggleCompact)
        addSubview(compactLabel)
        addSubview(compact)

        addSection(intervalSection, y: 266)
        for (index, picker) in pickers.enumerated() {
            addPicker(picker, y: 299 + CGFloat(index) * 35)
        }
        localize()
    }

    required init?(coder: NSCoder) { nil }

    private func addSection(_ section: NSTextField, y: CGFloat) {
        let divider = NSBox(frame: NSRect(x: 20, y: y, width: 296, height: 1))
        divider.boxType = .separator
        addSubview(divider)
        section.font = .systemFont(ofSize: 12, weight: .medium)
        section.textColor = .secondaryLabelColor
        section.frame = NSRect(x: 18, y: y + 10, width: 296, height: 19)
        addSubview(section)
    }

    private func addPicker(_ picker: SettingPicker, y: CGFloat) {
        picker.caption.frame = NSRect(x: 18, y: y + 5, width: 135, height: 20)
        picker.frame = NSRect(x: 155, y: y, width: 165, height: 30)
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
