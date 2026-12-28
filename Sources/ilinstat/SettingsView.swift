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
    private let preview = MenuPreview(frame: NSRect(x: 22, y: 64, width: PanelStyle.width - 44, height: 30))
    private let previewLabel = NSTextField(labelWithString: "")
    private let level = NSSlider(value: 54, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let percentage = NSTextField(labelWithString: "")
    private let pages = NSSegmentedControl(labels: ["", ""], trackingMode: .selectOne, target: nil, action: nil)
    private var displayViews: [NSView] = []
    private var monitoringViews: [NSView] = []
    private let preset = SettingPicker("preset")
    private let visibility = [NSSwitch(), NSSwitch(), NSSwitch()]
    private let visibilityKeys: [WritableKeyPath<Preferences, Bool>] = [\.showCPU, \.showRAM, \.showThermal]
    private let demand = NSSwitch()
    private let demandLabel = NSTextField(labelWithString: "")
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
    private let grouping = NSSwitch()
    private let groupLabel = NSTextField(labelWithString: "")
    private let recording = NSSwitch()
    private let recordLabel = NSTextField(labelWithString: "")
    private let cpuLimit = SettingPicker("cpuProcessLimit")
    private let ramLimit = SettingPicker("ramProcessLimit")
    private let pickers = [SettingPicker("cpuSeconds"), SettingPicker("ramSeconds"), SettingPicker("processSeconds")]
    private let keys: [WritableKeyPath<PollIntervals, Int>] = [\.cpu, \.ram, \.processes]
    #endif

    init(preferences: Preferences, onChange: @escaping (Preferences) -> Void) {
        self.preferences = preferences
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 740))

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

        addPreview()
        addPicker(language, y: 143)
        pages.selectedSegment = 0
        pages.segmentDistribution = .fillEqually
        pages.frame = NSRect(x: 15, y: 182, width: bounds.width - 30, height: 30)
        pages.target = self
        pages.action = #selector(showPage)
        addSubview(pages)

        let shared = subviews.count
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 222, width: bounds.width - 2 * inset, height: 248)))
        addPicker(preset, y: 232)
        for (i, picker) in [cpuStyle, ramStyle, thermalStyle].enumerated() {
            let y = CGFloat(270 + 38 * i)
            addPicker(picker, y: y)
            let toggle = visibility[i]
            toggle.identifier = .init(["showCPU", "showRAM", "showThermal"][i])
            toggle.target = self
            toggle.action = #selector(toggleDisplay(_:))
            toggle.sizeToFit()
            toggle.setFrameOrigin(NSPoint(x: 26, y: y + 14 - toggle.frame.height / 2))
            picker.caption.frame.origin.x = toggle.frame.maxX + 9
            picker.caption.frame.size.width = picker.frame.minX - picker.caption.frame.minX - 2
            addSubview(toggle)
        }

        // Leave room for “Compact menu bar” and both regular-size switches.
        for (label, control, x, end) in [(compactLabel, compact, CGFloat(26), CGFloat(202)),
                                        (accentLabel, accents, CGFloat(218), bounds.width - 26)] {
            control.sizeToFit()
            let right = end - control.frame.width
            control.setFrameOrigin(NSPoint(x: right, y: 401 - control.frame.height / 2))
            label.font = .systemFont(ofSize: 12)
            label.frame = NSRect(x: x, y: 392, width: right - x - 4, height: 19)
            control.target = self
            control.action = #selector(toggleDisplay(_:))
            addSubview(label)
            addSubview(control)
        }
        compact.identifier = .init("compactMenuBar")
        accents.identifier = .init("meterAccents")
        addSwitch(demand, label: demandLabel, id: "onlyWhenNeeded", y: 441)
        addPersonality()
        addFonts()
        displayViews = Array(subviews.dropFirst(shared))
        let start = subviews.count
        addSection(intervalSection, y: 222, height: 92)
        addColumns(pickers, y: 272)
        #if !APP_STORE
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 324, width: bounds.width - 2 * inset, height: 154)))
        addColumns([cpuLimit, ramLimit], y: 354)
        addSwitch(grouping, label: groupLabel, id: "groupByApp", y: 411)
        addSwitch(recording, label: recordLabel, id: "recordProcessHistory", y: 449)
        #endif
        monitoringViews = Array(subviews.dropFirst(start))
        localize()
    }

    required init?(coder: NSCoder) { nil }

    private func addPreview() {
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 59, width: bounds.width - 2 * inset, height: 74)))
        preview.identifier = .init("menuPreview")
        addSubview(preview)
        previewLabel.frame = NSRect(x: 26, y: 100, width: 78, height: 19)
        previewLabel.font = .systemFont(ofSize: 12)
        addSubview(previewLabel)
        level.identifier = .init("previewLoad")
        level.isContinuous = true
        level.frame = NSRect(x: 100, y: 97, width: 212, height: 24)
        level.target = self
        level.action = #selector(scrub)
        addSubview(level)
        percentage.frame = NSRect(x: 318, y: 100, width: 48, height: 19)
        percentage.font = ReadingFonts.menuBase
        percentage.alignment = .right
        addSubview(percentage)
    }

    @objc private func scrub() {
        let load = Int(level.doubleValue.rounded())
        percentage.stringValue = MenuBarFormat.percent(load)
        level.setAccessibilityValueDescription(percentage.stringValue)
        preview.show(preferences, level: load)
    }

    private func addSwitch(_ toggle: NSSwitch, label: NSTextField, id: String, y: CGFloat) {
        toggle.identifier = .init(id)
        toggle.target = self
        toggle.action = #selector(toggleDisplay(_:))
        toggle.sizeToFit()
        let x = bounds.width - 26 - toggle.frame.width
        toggle.setFrameOrigin(NSPoint(x: x, y: y - toggle.frame.height / 2))
        label.frame = NSRect(x: 26, y: y - 9, width: x - 30, height: 19)
        addSubview(label)
        addSubview(toggle)
    }

    @objc private func showPage() {
        let display = pages.selectedSegment == 0
        for view in displayViews { view.isHidden = !display }
        for view in monitoringViews { view.isHidden = display }
        customHint.isHidden = !display || preferences.personality != .custom
        #if APP_STORE
        let monitoringHeight: CGFloat = 326
        #else
        let monitoringHeight: CGFloat = 490
        #endif
        (window as? MenuBarPanel)?.fitBody(height: display ? 740 : monitoringHeight)
        scroll(.zero)
    }

    private func addFonts() {
        let inset = PanelStyle.inset
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 620, width: bounds.width - 2 * inset, height: 108)))
        addColumns([latin, cjk], y: 650)
        for picker in [latin, cjk] {
            let preview = picker === latin ? latinPreview : cjkPreview
            preview.identifier = picker === latin ? .init("latinPreview") : .init("cjkPreview")
            preview.frame = NSRect(x: picker.frame.minX + 2, y: 688, width: picker.frame.width - 4, height: 28)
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
        addSubview(PanelStyle.group(in: NSRect(x: inset, y: 480, width: bounds.width - 2 * inset, height: 130)))
        addPicker(personality, y: 490)
        personality.caption.font = .systemFont(ofSize: 13, weight: .semibold)
        customHint.frame = NSRect(x: 26, y: 510, width: 152, height: 16)
        customHint.font = .systemFont(ofSize: 11)
        customHint.textColor = .secondaryLabelColor
        addSubview(customHint)
        for (i, field) in words.enumerated() {
            let x = 26 + CGFloat(i % 2) * 176
            let y = 531 + CGFloat(i / 2) * 36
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
        commit()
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
        previewLabel.stringValue = text.text("Preview", "模擬負載", "模拟负载")
        level.setAccessibilityLabel(text.text("Simulated load", "模擬負載", "模拟负载"))
        pages.setLabel(text.text("Appearance", "外觀", "外观"), forSegment: 0)
        pages.setLabel(text.text("Monitoring", "監測", "监测"), forSegment: 1)
        let custom = text.text("Custom", "自訂", "自定义")
        let presets = MenuPreset.allCases.map { $0.title(in: text) } + [custom]
        preset.populate(text.text("Preset", "預設樣式", "预设样式"), choices: presets, selected: custom)
        preset.lastItem?.isEnabled = false
        preset.menu?.autoenablesItems = false
        demandLabel.stringValue = text.text("Only When Needed", "只在需要時顯示", "仅在需要时显示")
        demand.setAccessibilityLabel(demandLabel.stringValue)
        demand.toolTip = text.text("Cat by default. Show numbers at ≥80% CPU for 10 s. Hide at ≤60% for 15 s.",
                                   "平時只顯示貓。CPU 達 80% 持續 10 秒顯示數字，降至 60% 持續 15 秒收起。",
                                   "平时只显示猫。CPU 达到 80% 持续 10 秒显示数字，降至 60% 持续 15 秒收起。")
        demand.setAccessibilityHelp(demand.toolTip)
        demandLabel.toolTip = demand.toolTip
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
        thermalStyle.populate(text.thermal, choices: [text.thermalText, text.thermalIcon],
                              selected: preferences.thermalIcon ? text.thermalIcon : text.thermalText)
        personality.populate(text.personality, choices: ThermalPersonality.allCases.map { $0.title(in: text) },
                             selected: preferences.personality.title(in: text))
        showWords(text)

        #if APP_STORE
        let captions = ["CPU", "RAM"]
        #else
        groupLabel.stringValue = text.text("Group by App", "按 App 合併排行", "按应用合并排行")
        grouping.state = preferences.groupByApp ? .on : .off
        grouping.setAccessibilityLabel(groupLabel.stringValue)
        recordLabel.stringValue = text.text("Remember top processes for 15 min", "記住最近 15 分鐘的榜首程序", "记住最近 15 分钟的榜首进程")
        recording.state = preferences.recordProcessHistory ? .on : .off
        recording.setAccessibilityLabel(recordLabel.stringValue)
        recording.toolTip = text.text("Stored in memory only. Samples every 15 s while the dashboard is closed.",
                                      "只留在記憶體。面板關閉時每 15 秒取樣。",
                                      "仅保存在内存中。面板关闭时每 15 秒采样。")
        recordLabel.toolTip = recording.toolTip
        recording.setAccessibilityHelp(recording.toolTip)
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
        refreshDisplay()
        showPage()
    }

    private func refreshDisplay() {
        let mode = MenuPreset.allCases.firstIndex { $0.applying(to: preferences) == preferences }
        preset.selectItem(at: mode ?? MenuPreset.allCases.count)
        let count = visibilityKeys.filter { preferences[keyPath: $0] }.count
        let text = preferences.language.resolved()
        for (i, picker) in [cpuStyle, ramStyle, thermalStyle].enumerated() {
            let visible = preferences[keyPath: visibilityKeys[i]]
            let toggle = visibility[i]
            toggle.state = visible ? .on : .off
            toggle.isEnabled = !visible || count > 1
            toggle.setAccessibilityLabel(text.menuBar + ", " + picker.caption.stringValue)
            picker.isEnabled = visible && (i == 2 || !preferences.onlyWhenNeeded)
        }
        compact.state = preferences.compactMenuBar ? .on : .off
        compact.isEnabled = preferences.showCPU || preferences.showRAM
        compactLabel.textColor = compact.isEnabled ? .labelColor : .disabledControlTextColor
        demand.state = preferences.onlyWhenNeeded ? .on : .off
        demand.isEnabled = compact.isEnabled
        demandLabel.textColor = demand.isEnabled ? .labelColor : .disabledControlTextColor
        accents.state = preferences.meterAccents ? .on : .off
        accents.isEnabled = !preferences.onlyWhenNeeded && ((preferences.showCPU && preferences.cpuStyle != .percentage)
            || (preferences.showRAM && preferences.ramStyle != .percentage))
        accentLabel.textColor = accents.isEnabled ? .labelColor : .disabledControlTextColor
        scrub()
    }

    private func commit() {
        refreshDisplay()
        onChange(preferences)
    }

    @objc private func toggleDisplay(_ control: NSSwitch) {
        let enabled = control.state == .on
        if let i = visibility.firstIndex(of: control) {
            if control.isEnabled { preferences[keyPath: visibilityKeys[i]] = enabled }
            if !preferences.showCPU && !preferences.showRAM { preferences.onlyWhenNeeded = false }
        } else if control === compact { preferences.compactMenuBar = enabled }
        else if control === accents { preferences.meterAccents = enabled }
        else if control === demand { preferences.onlyWhenNeeded = enabled && demand.isEnabled }
        #if !APP_STORE
        if control === grouping { preferences.groupByApp = enabled }
        if control === recording { preferences.recordProcessHistory = enabled }
        #endif
        commit()
    }

    @objc private func selected(_ control: NSPopUpButton) {
        let index = control.indexOfSelectedItem
        guard index >= 0 else { return }
        if control === preset {
            guard MenuPreset.allCases.indices.contains(index) else { return }
            preferences = MenuPreset.allCases[index].applying(to: preferences)
            localize()
        } else if control === language {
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
        } else if control === ramStyle {
            preferences.ramStyle = UsageStyle.allCases[index]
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
        commit()
    }

    #if !APP_STORE
    @objc private func showUpdates() { onUpdates?() }
    #endif

    @objc private func dismiss() { window?.close() }
}
