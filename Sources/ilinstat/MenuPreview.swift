import AppKit

/// Same artwork and attributed text as the status item. No metrics, timers or writes.
final class MenuPreview: NSView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private var preferences = Preferences()
    private var level = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        icon.imageScaling = .scaleNone
        addSubview(icon)
        title.usesSingleLineMode = true
        addSubview(title)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) { nil }

    // Preset cards accept clicks even over the example itself.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    func show(_ prefs: Preferences, level: Int) {
        self.preferences = prefs
        self.level = level
        refresh()
    }

    private func refresh() {
        let language = preferences.language.resolved()
        let labels = preferences.personality.labels(in: language, custom: preferences.customThermal)
        let style = MenuBarFormat(language: language, compact: preferences.compactMenuBar,
                                  labels: labels, showCPU: preferences.showCPU,
                                  showRAM: preferences.showRAM, showThermal: preferences.showThermal)
        let fonts = ReadingFonts(preferences.fonts)
        // Scrubbing previews both endpoints instantly. It never feeds MenuDemand.
        var graphics = MenuBarGraphics(preferences: preferences, font: fonts.menuLatin,
                                       expanded: level >= MenuDemand.high)
        graphics?.nativeGap = 0
        let thermal: ProcessInfo.ThermalState = switch level {
        case ..<40: .nominal
        case ..<70: .fair
        case ..<90: .serious
        default: .critical
        }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let image = graphics?.image(cpu: level, ram: level, thermal: thermal, dark: dark)
        let text = style.attributedTitle(cpu: level, ram: level, thermal: thermal, graphics: graphics, fonts: fonts)
        let imageWidth = image?.size.width ?? 0
        let textWidth = ceil(text.size().width)
        let x = floor((bounds.width - imageWidth - textWidth) / 2)
        icon.image = image
        icon.contentTintColor = image?.isTemplate == true ? .labelColor : nil
        icon.frame = NSRect(x: x, y: floor(bounds.midY - 9), width: imageWidth, height: 18)
        title.attributedStringValue = text
        let height = ceil(text.size().height)
        title.frame = NSRect(x: x + imageWidth - 2, y: floor(bounds.midY - height / 2),
                             width: textWidth + 4, height: height)
        let reading = MenuBarFormat(language: language, compact: false, showCPU: preferences.showCPU,
                                    showRAM: preferences.showRAM, showThermal: preferences.showThermal)
        let resting = preferences.onlyWhenNeeded && level < MenuDemand.high
        let value = resting ? language.text("Resting cat", "休息中的貓", "休息中的猫")
                            : reading.title(cpu: level, ram: level, thermal: thermal)
        setAccessibilityLabel(language.text("Menu bar preview", "選單列預覽", "菜单栏预览"))
        setAccessibilityValue(value)
    }
}

final class PresetView: NSView {
    override var isFlipped: Bool { true }
    private let preferences: Preferences
    private let finish: (Preferences?) -> Void

    init(preferences: Preferences, onSelect: @escaping (Preferences?) -> Void) {
        self.preferences = preferences
        finish = onSelect
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 275))
        let language = preferences.language.resolved()
        let heading = NSTextField(labelWithString: language.text("Pick your menu bar", "選擇選單列樣式", "选择菜单栏样式"))
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.frame = NSRect(x: 22, y: 19, width: 250, height: 24)
        addSubview(heading)
        let skip = NSButton(title: language.text("Skip", "略過", "跳过"), target: self, action: #selector(skip))
        skip.usePanelStyle()
        skip.frame = NSRect(x: bounds.width - 99, y: 13, width: 84, height: 36)
        addSubview(skip)
        for (index, preset) in MenuPreset.allCases.enumerated() {
            let style = preset.applying(to: preferences)
            let button = NSButton(title: preset.title(in: language), target: self, action: #selector(choose))
            button.usePanelStyle()
            if #unavailable(macOS 26.0) { button.bezelStyle = .regularSquare }
            button.alignment = .left
            button.tag = index
            let y = CGFloat(62 + index * 70)
            button.frame = NSRect(x: 14, y: y, width: bounds.width - 28, height: 60)
            addSubview(button)
            let example = MenuPreview(frame: NSRect(x: 126, y: y, width: bounds.width - 158, height: 60))
            example.show(style, level: 54)
            example.setAccessibilityElement(false)
            addSubview(example)
            let cpu = language.usageStyle(style.cpuStyle)
            let ram = language.usageStyle(style.ramStyle)
            let thermal = style.thermalIcon ? language.thermalIcon : style.personality.title(in: language)
            button.setAccessibilityLabel("\(button.title), CPU \(cpu), RAM \(ram), \(language.thermal) \(thermal)")
        }
    }

    required init?(coder: NSCoder) { nil }

    @objc private func skip() { finish(nil) }

    @objc private func choose(_ button: NSButton) {
        finish(MenuPreset.allCases[button.tag].applying(to: preferences))
    }
}
