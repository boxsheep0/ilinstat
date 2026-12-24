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
        // VoiceOver needs the section to distinguish repeated CPU and RAM controls.
        setAccessibilityLabel(section.map { "\($0), \(label)" } ?? label)
        removeAllItems()
        addItems(withTitles: choices)
        selectItem(withTitle: selected)
    }
}

/// A single selection commits immediately. Done and Escape only dismiss the panel.
final class SettingsView: NSView, NSTextFieldDelegate {
    override var isFlipped: Bool { true }

    private var preferences: Preferences
    private let onChange: (Preferences) -> Void
    private let heading = NSTextField(labelWithString: "")
    private let displaySection = NSTextField(labelWithString: "")
    private let intervalSection = NSTextField(labelWithString: "")
    private let done = NSButton(title: "", target: nil, action: nil)
    #if !APP_STORE
    private let updates = NSButton(title: "", target: nil, action: nil)
    var onUpdates: (() -> Void)?
    #endif
    private let language = SettingPicker("language")
    private let cpuStyle = SettingPicker("cpuStyle")
    private let ramStyle = SettingPicker("ramStyle")
    private let thermalStyle = SettingPicker("thermalStyle")
    private let personality = SettingPicker("personality")
    private let catalog = FontCatalog()
    private let latin = SettingPicker("latinFont")
    private let cjk = SettingPicker("cjkFont")
    private let latinPreview = NSTextField(labelWithString: "")
    private let cjkPreview = NSTextField(labelWithString: "")
    private let customHint = NSTextField(labelWithString: "")
    private let words = ThermalLabels.states.map { _ in NSTextField() }
    private let symbols = ThermalLabels.states.map { NSImageView(image: ThermalGlyph.image(for: $0)) }
    private let compactLabel = NSTextField(labelWithString: "")
    private let compact = NSSwitch()
    private let accentLabel = NSTextField(labelWithString: "")
    private let accents = NSSwitch()
    #if APP_STORE
    private let pickers = [SettingPicker("cpuSeconds"), SettingPicker("ramSeconds")]
    private let keys: [WritableKeyPath<PollIntervals, Int>] = [\.cpu, \.ram]
    #else
    private let cpuLimit = SettingPicker("cpuProcessLimit")
    private let ramLimit = SettingPicker("ramProcessLimit")
    private let pickers = [SettingPicker("cpuSeconds"), SettingPicker("ramSeconds"), SettingPicker("processSeconds")]
    private let keys: [WritableKeyPath<PollIntervals, Int>] = [\.cpu, \.ram, \.processes]
    #endif

    init(preferences: Preferences, onChange: @escaping (Preferences) -> Void) {
        self.preferences = preferences
        self.onChange = onChange
        #if APP_STORE
        let intervalsTop: CGFloat = 556
        #else
        let intervalsTop: CGFloat = 634
        #endif
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: intervalsTop + 104))

        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 22, y: 19, width: 205, height: 24)
        addSubview(heading)
        #if !APP_STORE
        heading.frame.size.width = 140
        updates.usePanelStyle()
        updates.frame = NSRect(x: bounds.width - 219, y: 13, width: 112, height: 36)
        updates.target = self
        updates.action = #selector(showUpdates)
        addSubview(updates)
        #endif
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

        // Leave room for “Compact menu bar” and both regular-size switches.
        for (label, control, x, end) in [(compactLabel, compact, CGFloat(26), CGFloat(202)),
                                        (accentLabel, accents, CGFloat(218), bounds.width - 26)] {
            control.sizeToFit()
            let right = end - control.frame.width
            control.setFrameOrigin(NSPoint(x: right, y: 260 - control.frame.height / 2))
            label.font = .systemFont(ofSize: 12)
            label.frame = NSRect(x: x, y: 251, width: right - x - 4, height: 19)
            control.target = self
            control.action = #selector(toggleDisplay(_:))
            addSubview(label)
            addSubview(control)
        }
        compact.identifier = .init("compactMenuBar")
        accents.identifier = .init("meterAccents")
        compact.state = preferences.compactMenuBar ? .on : .off
        accents.state = preferences.meterAccents ? .on : .off

        addPersonality()
        addFonts()
        #if !APP_STORE
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 556, width: bounds.width - 2 * inset, height: 68)))
        addColumns([cpuLimit, ramLimit], y: 586)
        #endif
        addSection(intervalSection, y: intervalsTop, height: 92)
        addColumns(pickers, y: intervalsTop + 50)
        localize()
    }

    required init?(coder: NSCoder) { nil }

    private func addFonts() {
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 438, width: bounds.width - 2 * inset, height: 108)))
        addColumns([latin, cjk], y: 468)
        for picker in [latin, cjk] {
            let preview = picker === latin ? latinPreview : cjkPreview
            preview.identifier = picker === latin ? .init("latinPreview") : .init("cjkPreview")
            preview.frame = NSRect(x: picker.frame.minX + 2, y: 506, width: picker.frame.width - 4, height: 28)
            preview.usesSingleLineMode = true
            addSubview(preview)
        }
    }

    private func populateFonts(_ text: AppLanguage) {
        func populate(_ picker: SettingPicker, label: String, families: [String], current: String?) {
            picker.caption.stringValue = label
            picker.setAccessibilityLabel(label)
            picker.removeAllItems()
            picker.addItem(withTitle: text.followSystem)
            for family in families {
                if !FontCatalog.favorites.contains(family),
                   let last = picker.lastItem?.representedObject as? String, FontCatalog.favorites.contains(last) {
                    picker.menu?.addItem(.separator())
                }
                let item = NSMenuItem(title: FontCatalog.displayName(family), action: nil, keyEquivalent: "")
                item.representedObject = family
                picker.menu?.addItem(item)
                if current == family { picker.select(item) }
            }
            picker.toolTip = picker.titleOfSelectedItem
        }
        populate(latin, label: text.latinFont, families: catalog.latin, current: preferences.fonts.latin)
        populate(cjk, label: text.cjkFont, families: catalog.cjk, current: preferences.fonts.cjk)
        previewFonts()
    }

    private func previewFonts() {
        let fonts = ReadingFonts(preferences.fonts)
        for (field, sample) in [(latinPreview, "Aa  CPU 68%"), (cjkPreview, "漢字  かな  한글")] {
            let preview = NSMutableAttributedString(attributedString: fonts.attributed(
                sample, base: .systemFont(ofSize: 16), maxWidth: field.frame.width - 6, maxHeight: 25))
            preview.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: preview.length))
            field.attributedStringValue = preview
        }
    }

    private func addPersonality() {
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 298, width: bounds.width - 2 * inset, height: 130)))
        addPicker(personality, y: 308)
        personality.caption.font = .systemFont(ofSize: 13, weight: .semibold)
        customHint.frame = NSRect(x: 26, y: 328, width: 152, height: 16)
        customHint.font = .systemFont(ofSize: 11)
        customHint.textColor = .secondaryLabelColor
        addSubview(customHint)
        for (i, field) in words.enumerated() {
            let x = 26 + CGFloat(i % 2) * 176
            let y = 349 + CGFloat(i / 2) * 36
            let icon = symbols[i]
            icon.frame = NSRect(x: x, y: y + 2, width: 20, height: 20)
            icon.contentTintColor = [.systemTeal, .systemOrange, .systemRed, .systemRed][i]
            icon.setAccessibilityElement(false)
            addSubview(icon)
            field.identifier = .init("thermalWord\(i)")
            field.frame = NSRect(x: x + 26, y: y, width: 138, height: 25)
            field.bezelStyle = .roundedBezel
            field.usesSingleLineMode = true
            field.cell?.isScrollable = true
            field.delegate = self
            addSubview(field)
        }
    }

    private func showWords(_ text: AppLanguage) {
        let custom = preferences.personality == .custom
        let labels = custom ? preferences.customThermal : preferences.personality.labels(in: text)
        customHint.isHidden = !custom
        customHint.stringValue = text.customLength
        for (i, state) in ThermalLabels.states.enumerated() {
            let field = words[i]
            let actual = text.thermalLabel(state)
            field.isBezeled = custom
            field.drawsBackground = custom
            field.isEditable = custom
            field.isSelectable = custom
            field.frame.origin.y = symbols[i].frame.midY - (custom ? 12 : 8)
            field.placeholderString = actual
            field.stringValue = labels[state]
            fitWord(field)
            field.setAccessibilityLabel(actual)
            field.toolTip = actual
            symbols[i].toolTip = actual
        }
    }

    private func fitWord(_ field: NSTextField) {
        let text = field.stringValue as NSString
        let available = field.frame.width - (field.isBezeled ? 22 : 4)
        for size in stride(from: 13, through: 8, by: -1) {
            let font = NSFont.systemFont(ofSize: CGFloat(size))
            if text.size(withAttributes: [.font: font]).width <= available || size == 8 {
                if field.font != font { field.font = font }
                return
            }
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        guard preferences.personality == .custom, let field = notification.object as? NSTextField,
              let index = words.firstIndex(of: field) else { return }
        let editor = field.currentEditor() as? NSTextView
        // Leave marked text alone while the user is choosing a Chinese input candidate.
        guard editor?.hasMarkedText() != true else { return }
        let value = ThermalLabels.customWord(field.stringValue)
        if value != field.stringValue {
            field.stringValue = value
            editor?.string = value
            editor?.setSelectedRange(NSRange(location: value.utf16.count, length: 0))
        }
        let state = ThermalLabels.states[index]
        guard preferences.customThermal[state] != value else { return }
        fitWord(field)
        preferences.customThermal[state] = value
        onChange(preferences)
    }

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

    private func addColumns(_ controls: [SettingPicker], y: CGFloat) {
        let stride = (bounds.width - 40) / CGFloat(controls.count)
        for (index, picker) in controls.enumerated() {
            addPicker(picker, y: y)
            let x = 24 + (stride * CGFloat(index)).rounded()
            let width = stride.rounded() - 8
            if controls.count == 3 {
                picker.controlSize = .small
                picker.font = .systemFont(ofSize: 12)
            }
            picker.caption.frame = NSRect(x: x + 2, y: y - 20, width: width - 4, height: 18)
            picker.caption.font = .systemFont(ofSize: 12, weight: controls.count == 2 ? .semibold : .regular)
            picker.frame = NSRect(x: x, y: y, width: width, height: 30)
        }
    }

    func localize() {
        let text = preferences.language.resolved()
        heading.stringValue = text.settings
        #if !APP_STORE
        updates.title = text.updates + "…"
        #endif
        populateFonts(text)
        compactLabel.stringValue = text.compactMenuBar
        compact.setAccessibilityLabel(text.compactMenuBar)
        accentLabel.stringValue = text.meterAccents
        accents.setAccessibilityLabel(text.meterAccents)
        done.title = text.done
        displaySection.stringValue = text.menuBar
        intervalSection.stringValue = text.intervals
        language.populate(text.language, choices: AppLanguage.allCases.map(text.name),
                          selected: text.name(of: preferences.language))
        let styles = UsageStyle.allCases.map(text.usageStyle)
        cpuStyle.populate("CPU", section: text.menuBar, choices: styles, selected: text.usageStyle(preferences.cpuStyle))
        ramStyle.populate("RAM", section: text.menuBar, choices: styles, selected: text.usageStyle(preferences.ramStyle))
        for (picker, name) in [(cpuStyle, "CPU"), (ramStyle, "RAM")] {
            for (item, style) in zip(picker.itemArray, UsageStyle.allCases) {
                item.image = UsageMeter(style, label: name, font: ReadingFonts.menuBase).preview()
            }
        }
        updateAccentAvailability()
        thermalStyle.populate(text.thermal, choices: [text.thermalText, text.thermalIcon],
                              selected: preferences.thermalIcon ? text.thermalIcon : text.thermalText)
        personality.populate(text.personality, choices: ThermalPersonality.allCases.map { $0.title(in: text) },
                             selected: preferences.personality.title(in: text))
        showWords(text)

        #if APP_STORE
        let captions = ["CPU", "RAM"]
        #else
        let limits = ProcessLimits.choices.map(text.topProcesses)
        cpuLimit.populate(text.cpuRanking, choices: limits, selected: text.topProcesses(preferences.processLimits.cpu))
        ramLimit.populate(text.ramRanking, choices: limits, selected: text.topProcesses(preferences.processLimits.ram))
        let captions = ["CPU", "RAM", text.processes]
        #endif
        let choices = PollIntervals.choices.map(text.seconds)
        for (index, picker) in pickers.enumerated() {
            picker.populate(captions[index], section: text.intervals, choices: choices,
                            selected: text.seconds(preferences.intervals[keyPath: keys[index]]))
        }
    }

    private func updateAccentAvailability() {
        accents.isEnabled = preferences.cpuStyle != .percentage || preferences.ramStyle != .percentage
        accentLabel.textColor = accents.isEnabled ? .labelColor : .disabledControlTextColor
    }

    @objc private func toggleDisplay(_ control: NSSwitch) {
        if control === compact { preferences.compactMenuBar = compact.state == .on }
        else { preferences.meterAccents = accents.state == .on }
        onChange(preferences)
    }

    @objc private func selected(_ control: NSPopUpButton) {
        let index = control.indexOfSelectedItem
        guard index >= 0 else { return }
        if control === language {
            preferences.language = AppLanguage.allCases[index]
            localize()
        } else if control === latin || control === cjk {
            let family = control.selectedItem?.representedObject as? String
            if control === latin { preferences.fonts.latin = family }
            else { preferences.fonts.cjk = family }
            control.toolTip = control.titleOfSelectedItem
            previewFonts()
        } else if control === cpuStyle {
            preferences.cpuStyle = UsageStyle.allCases[index]
            updateAccentAvailability()
        } else if control === ramStyle {
            preferences.ramStyle = UsageStyle.allCases[index]
            updateAccentAvailability()
        } else if control === thermalStyle {
            preferences.thermalIcon = index == 1
        } else if control === personality {
            preferences.personality = ThermalPersonality.allCases[index]
            showWords(preferences.language.resolved())
        } else if let row = pickers.firstIndex(where: { $0 === control }) {
            preferences.intervals[keyPath: keys[row]] = PollIntervals.choices[index]
        }
        #if !APP_STORE
        if control === cpuLimit {
            preferences.processLimits = ProcessLimits(cpu: ProcessLimits.choices[index], ram: preferences.processLimits.ram)
        } else if control === ramLimit {
            preferences.processLimits = ProcessLimits(cpu: preferences.processLimits.cpu, ram: ProcessLimits.choices[index])
        }
        #endif
        onChange(preferences)
    }

    #if !APP_STORE
    @objc private func showUpdates() { onUpdates?() }
    #endif

    @objc private func dismiss() { window?.close() }
}
