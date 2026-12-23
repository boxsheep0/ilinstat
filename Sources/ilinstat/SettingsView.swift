import AppKit

/// A single selection commits immediately. Done and Escape only dismiss the panel.
final class SettingsView: NSView {
    override var isFlipped: Bool { true }

    private var preferences: Preferences
    private let onChange: (Preferences) -> Void
    private let heading = NSTextField(labelWithString: "")
    private let section = NSTextField(labelWithString: "")
    private let done = NSButton(title: "", target: nil, action: nil)
    private let labels = (0..<4).map { _ in NSTextField(labelWithString: "") }
    private let language = NSPopUpButton(frame: .zero, pullsDown: false)
    private let compactLabel = NSTextField(labelWithString: "")
    private let compact = NSSwitch()
    private let pickers = (0..<3).map { _ in NSPopUpButton(frame: .zero, pullsDown: false) }
    private let keys: [WritableKeyPath<PollIntervals, Int>] = [\.cpu, \.ram, \.processes]

    init(preferences: Preferences, onChange: @escaping (Preferences) -> Void) {
        self.preferences = preferences
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: 336, height: 283))

        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 18, y: 17, width: 205, height: 24)
        addSubview(heading)
        done.frame = NSRect(x: 239, y: 11, width: 83, height: 34)
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        done.target = self
        done.action = #selector(dismiss)
        addSubview(done)

        compactLabel.frame = NSRect(x: 18, y: 93, width: 230, height: 20)
        compact.sizeToFit()
        compact.setFrameOrigin(NSPoint(x: 316 - compact.frame.width, y: 103 - compact.frame.height / 2))
        compact.state = preferences.compactMenuBar ? .on : .off
        compact.target = self
        compact.action = #selector(toggleCompact)

        let divider = NSBox(frame: NSRect(x: 20, y: 128, width: 296, height: 1))
        divider.boxType = .separator
        addSubview(divider)
        section.font = .systemFont(ofSize: 12, weight: .medium)
        section.textColor = .secondaryLabelColor
        section.frame = NSRect(x: 18, y: 139, width: 296, height: 19)
        addSubview(section)

        for (index, control) in ([language] + pickers).enumerated() {
            let y = CGFloat([51, 162, 199, 236][index])
            labels[index].frame = NSRect(x: 18, y: y + 5, width: 135, height: 20)
            control.frame = NSRect(x: 155, y: y, width: 165, height: 30)
            control.target = self
            control.action = #selector(selected)
            addSubview(labels[index])
            addSubview(control)
            if control === language {
                addSubview(compactLabel)
                addSubview(compact)
            }
        }
        localize()
    }

    required init?(coder: NSCoder) { nil }

    func localize() {
        let text = preferences.language.resolved()
        heading.stringValue = text.settings
        compactLabel.stringValue = text.compactMenuBar
        compact.setAccessibilityLabel(text.compactMenuBar)
        done.title = text.done
        section.stringValue = text.intervals
        let captions = [text.language, "CPU", "RAM", text.processes]
        for (i, control) in ([language] + pickers).enumerated() {
            labels[i].stringValue = captions[i]
            control.setAccessibilityLabel(captions[i])
        }
        language.removeAllItems()
        language.addItems(withTitles: AppLanguage.allCases.map(text.name))
        language.selectItem(withTitle: text.name(of: preferences.language))
        for (picker, key) in zip(pickers, keys) {
            picker.removeAllItems()
            for seconds in PollIntervals.choices {
                picker.addItem(withTitle: text.seconds(seconds))
                picker.lastItem?.tag = seconds
            }
            picker.selectItem(withTag: preferences.intervals[keyPath: key])
        }
    }

    @objc private func toggleCompact() {
        preferences.compactMenuBar = compact.state == .on
        onChange(preferences)
    }

    @objc private func selected(_ control: NSPopUpButton) {
        if control === language {
            let index = control.indexOfSelectedItem
            guard AppLanguage.allCases.indices.contains(index) else { return }
            preferences.language = AppLanguage.allCases[index]
            localize()
        } else if let index = pickers.firstIndex(of: control), let item = control.selectedItem {
            preferences.intervals[keyPath: keys[index]] = item.tag
        }
        onChange(preferences)
    }

    @objc private func dismiss() { window?.close() }
}
