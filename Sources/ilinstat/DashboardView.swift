import AppKit

enum DashboardFormat {
    static func cpu(_ percent: Double) -> String {
        if percent > 0 && percent < 0.05 { return "<0.1%" }
        return String(format: "%.1f%%", percent)
    }

    static func memory(_ bytes: Double) -> String {
        let mb = bytes / 1_048_576
        if mb < 1 && mb > 0 { return "<1 MB" }
        if mb < 1024 { return String(format: "%.0f MB", mb) }
        return String(format: "%.1f GB", mb / 1024)
    }

    static func capacity(_ ram: MemoryUsage) -> String {
        String(format: "%.1f / %.0f GB", Double(ram.used) / 1_073_741_824, Double(ram.total) / 1_073_741_824)
    }
}

// NSTextField normally derives its accessibility value from the visible string.
private final class ThermalText: ReadingLabel {
    var actual = ""
    override func accessibilityValue() -> String? { actual }
}

final class DashboardView: NSView {
    private let cpu: UsageSection
    private let ram: UsageSection
    private let rankingsHeight: CGFloat
    private let language: AppLanguage
    private let labels: ThermalLabels
    private let fonts: ReadingFonts
    private let thermalIcon = NSImageView()
    private let thermalText = ThermalText("", font: .systemFont(ofSize: 17, weight: .semibold))
    private let options: NSMenu
    #if !APP_STORE
    private weak var optionsButton: NSButton?
    #endif
    private let onSettings: () -> Void
    private let processInterval: Int
    private var thermal: ProcessInfo.ThermalState
    #if APP_STORE
    private var history = StoreHistory()
    #else
    private var latest: ProcessRanking?
    private var sampling = false
    #endif
    private var playground: PlaygroundView?
    override var isFlipped: Bool { true }

    init(options: NSMenu, language: AppLanguage, thermal: ProcessInfo.ThermalState,
         labels: ThermalLabels? = nil, processInterval: Int = 2,
         processLimits: ProcessLimits = ProcessLimits(), fonts: ReadingFonts = ReadingFonts(),
         onSettings: @escaping () -> Void) {
        self.options = options
        self.language = language
        self.processInterval = processInterval
        self.fonts = fonts
        self.thermal = thermal
        self.labels = labels ?? ThermalPersonality.standard.labels(in: language)
        self.onSettings = onSettings
        cpu = UsageSection(title: "CPU", limit: processLimits.cpu, labels: language.cpuLabels,
                           colors: [.systemBlue, .systemOrange, .tertiaryLabelColor], language: language, fonts: fonts)
        ram = UsageSection(title: "RAM", limit: processLimits.ram, labels: language.ramLabels,
                           colors: [.systemPurple, .systemTeal, .systemOrange], language: language, fonts: fonts)
        let width = PanelStyle.width
        rankingsHeight = cpu.frame.height + ram.frame.height + 82
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: rankingsHeight))

        thermalIcon.frame = NSRect(x: 21, y: 20, width: 24, height: 22)
        thermalIcon.setAccessibilityElement(false)
        thermalText.usesSingleLineMode = true
        thermalText.identifier = .init("thermalState")
        addSubview(thermalIcon)
        addSubview(thermalText)

        cpu.setFrameOrigin(NSPoint(x: PanelStyle.inset, y: 60))
        ram.setFrameOrigin(NSPoint(x: PanelStyle.inset, y: cpu.frame.maxY + 10))
        addSubview(cpu)
        addSubview(ram)
        let activity = NSButton(title: language.activityMonitor, target: self, action: #selector(openActivityMonitor))
        activity.image = NSImage(systemSymbolName: "arrow.up.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
        activity.imagePosition = .imageTrailing
        activity.usePanelStyle()
        activity.font = .systemFont(ofSize: 12, weight: .medium)
        if !fonts.usesSystem {
            activity.attributedTitle = fonts.attributed(language.activityMonitor, base: .systemFont(ofSize: 12, weight: .medium),
                                                        maxHeight: 18)
        }
        activity.sizeToFit()
        let activityWidth = activity.frame.width + 6
        activity.frame = NSRect(x: width - 142 - activityWidth, y: 13, width: activityWidth, height: 36)

        func addButton(_ symbol: String, _ label: String, x: CGFloat, action: Selector) {
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)!
            let button = NSButton(image: image, target: self, action: action)
            button.usePanelStyle(circular: true)
            button.symbolConfiguration = .init(pointSize: 15, weight: .medium)
            button.frame = NSRect(x: x, y: 13, width: 36, height: 36)
            button.toolTip = label
            button.setAccessibilityLabel(label)
            #if !APP_STORE
            if action == #selector(showOptions(_:)) { optionsButton = button }
            #endif
            addSubview(button)
        }
        // Size the header once for all four labels. A long custom word can borrow
        // the Activity Monitor title's space without moving buttons as the Mac heats up.
        let widest = self.labels.values.map { word in
            thermalText.show(word, fonts: fonts)
            return thermalText.intrinsicContentSize.width
        }.max() ?? 0
        let short = widest > activity.frame.minX - 56
        if short {
            addButton("waveform.path.ecg", language.activityMonitor, x: width - 178,
                      action: #selector(openActivityMonitor))
        } else {
            addSubview(activity)
        }
        let available = (short ? width - 178 : activity.frame.minX) - 56
        thermalText.frame = NSRect(x: 50, y: 19, width: available, height: 24)
        if fonts.usesSystem && widest > available {
            thermalText.font = .systemFont(ofSize: floor(16 * available / widest), weight: .semibold)
        }
        update(thermal: thermal)
        addButton("gamecontroller", language.playground, x: width - 135, action: #selector(openPlayground))
        addButton("gearshape", language.settings, x: width - 92, action: #selector(showSettings))
        addButton("ellipsis", language.options, x: width - 50, action: #selector(showOptions))
    }

    required init?(coder: NSCoder) { nil }

    #if !APP_STORE
    func showUpdateReminder(_ status: UpdateStatus) {
        let available = status.offeredVersion != nil
        let label = available ? language.options + ", " + language.updateDescription(status) : language.options
        optionsButton?.image = NSImage(systemSymbolName: available ? "arrow.down.circle.fill" : "ellipsis",
                                       accessibilityDescription: label)
        optionsButton?.contentTintColor = available ? .controlAccentColor : nil
        optionsButton?.toolTip = label
        optionsButton?.setAccessibilityLabel(label)
    }
    #endif

    func update(thermal: ProcessInfo.ThermalState) {
        self.thermal = thermal
        playground?.update(thermal: thermal)
        let actual = "\(language.thermal), \(language.thermalLabel(thermal))"
        thermalText.actual = language.thermalLabel(thermal)
        thermalText.show(labels[thermal], fonts: fonts, fit: true)
        thermalText.toolTip = actual
        thermalIcon.toolTip = actual
        thermalText.setAccessibilityLabel(actual)
        thermalIcon.image = ThermalGlyph.image(for: thermal)
        thermalIcon.contentTintColor = switch thermal {
        case .nominal: .systemTeal
        case .fair: .systemOrange
        case .serious, .critical: .systemRed
        @unknown default: .secondaryLabelColor
        }
    }

    func update(cpu usage: CPUUsage?, ram memory: MemoryUsage?) {
        if let usage {
            let parts = [usage.user, usage.system, usage.idle]
            let values = parts.map { DashboardFormat.cpu(100 * Double($0) / Double(usage.total)) }
            cpu.update(percent: usage.percent, parts: parts, total: usage.total, values: values)
        }
        if let memory {
            let parts = [memory.app, memory.wired, memory.compressed]
            let values = parts.map { DashboardFormat.memory(Double($0)) }
            ram.update(percent: memory.percent, parts: parts, total: memory.total, values: values,
                       detail: DashboardFormat.capacity(memory))
        }
    }

    #if APP_STORE
    func update(history: StoreHistory) {
        let newCPU = history.cpuCount != self.history.cpuCount
        let newRAM = history.ramCount != self.history.ramCount
        guard newCPU || newRAM else { return }
        self.history = history
        update(cpu: newCPU ? history.cpu.last : nil, ram: newRAM ? history.ram.last : nil)
        if newCPU { cpu.chart.update(history.cpu.map { 100 * Double($0.user + $0.system) / Double($0.total) }) }
        if newRAM { ram.chart.update(history.ram.map { 100 * Double($0.used) / Double($0.total) }) }
        playground?.update(history: history)
    }
    #else
    func sampleWillBegin() {
        sampling = true
        playground?.sampleWillBegin()
    }

    func update(processes: ProcessRanking) {
        sampling = false
        latest = processes
        if let playground {
            playground.update(processes: processes)
            return
        }
        showRankings(processes)
    }

    private func showRankings(_ processes: ProcessRanking) {
        if let rows = processes.cpu { cpu.show(rows, format: DashboardFormat.cpu) }
        ram.show(processes.ram, format: DashboardFormat.memory)
    }
    #endif

    @objc private func openPlayground() {
        guard playground == nil else { return }
        subviews.forEach { $0.isHidden = true }
        showPage(height: 546)
        #if APP_STORE
        let view = PlaygroundView(frame: bounds, language: language, interval: processInterval,
                                  thermal: thermal, history: history) { [weak self] in
            self?.closePlayground()
        }
        #else
        let view = PlaygroundView(frame: bounds, language: language, interval: processInterval,
                                  thermal: thermal, ranking: latest, sampling: sampling) { [weak self] in
            self?.closePlayground()
        }
        #endif
        playground = view
        addSubview(view)
    }

    func closePlayground() {
        guard let playground else { return }
        playground.stop()
        playground.removeFromSuperview()
        self.playground = nil
        showPage(height: rankingsHeight)
        subviews.forEach { $0.isHidden = false }
        #if !APP_STORE
        if let latest { showRankings(latest) }
        #endif
    }

    private func showPage(height: CGFloat) {
        if let panel = window as? MenuBarPanel {
            panel.fitBody(height: height)
        } else {
            setFrameSize(NSSize(width: frame.width, height: height))
        }
        if enclosingScrollView != nil { scroll(.zero) }
    }

    @objc private func showSettings() { onSettings() }

    @objc private func showOptions(_ sender: NSButton) {
        options.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else {
            NSSound.beep()
            return
        }
        window?.close()
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

/// Always style from the original font. Reading back the last attributed run
/// would shrink the next value or reuse the wrong script after a process changes.
private class ReadingLabel: NSTextField {
    private let base: NSFont

    init(_ text: String, font: NSFont, color: NSColor = .labelColor) {
        base = font
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
        self.font = font
        textColor = color
        lineBreakMode = .byTruncatingTail
        maximumNumberOfLines = 1
        stringValue = text
    }

    required init?(coder: NSCoder) { nil }

    func show(_ text: String, fonts: ReadingFonts, fit: Bool = false) {
        guard !fonts.usesSystem else { stringValue = text; return }
        let styled = fonts.attributed(text, base: base, maxWidth: fit ? bounds.width - 5 : .infinity,
                                      maxHeight: bounds.height > 0 ? bounds.height : .infinity)
        let value = NSMutableAttributedString(attributedString: styled)
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = lineBreakMode
        value.addAttributes([.paragraphStyle: style, .foregroundColor: textColor ?? .labelColor],
                            range: NSRange(location: 0, length: value.length))
        attributedStringValue = value
    }
}

private final class UsageSection: NSView {
    override var isFlipped: Bool { true }

    private let percent = ReadingLabel("–", font: .monospacedDigitSystemFont(ofSize: 16, weight: .semibold))
    private let detail = ReadingLabel("", font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
    private let ring = BreakdownRing()
    private let fonts: ReadingFonts
    private let values: [ReadingLabel]
    #if APP_STORE
    let chart: HistoryChart
    #else
    private let rows: [ProcessRow]
    private let status: ReadingLabel
    private let noProcesses: String
    #endif

    init(title: String, limit: Int, labels: [String], colors: [NSColor], language: AppLanguage, fonts: ReadingFonts) {
        self.fonts = fonts
        values = labels.map { _ in
            ReadingLabel("–", font: .monospacedDigitSystemFont(ofSize: 13, weight: .medium))
        }
        #if APP_STORE
        chart = HistoryChart(title: title, color: colors[0], language: language, fonts: fonts)
        let height: CGFloat = 232
        #else
        rows = (0..<limit).map { _ in ProcessRow() }
        status = ReadingLabel(language.sampling, font: .systemFont(ofSize: 13), color: .secondaryLabelColor)
        noProcesses = language.noProcesses
        let rowHeight: CGFloat = 27
        let listTop: CGFloat = 88
        let listHeight = CGFloat(limit) * rowHeight
        let height = listTop + listHeight + 9
        #endif
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width - PanelStyle.inset * 2, height: height))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)
        addSubview(PanelStyle.group(in: bounds))
        ring.frame = NSRect(x: 14, y: 14, width: 66, height: 66)
        ring.colors = colors
        ring.setAccessibilityElement(false)
        addSubview(ring)
        percent.frame = NSRect(x: 18, y: 36, width: 58, height: 22)
        percent.alignment = .center
        addSubview(percent)

        let heading = ReadingLabel(title, font: .systemFont(ofSize: 17, weight: .semibold))
        heading.frame = NSRect(x: 94, y: 12, width: 62, height: 22)
        heading.show(title, fonts: fonts, fit: true)
        addSubview(heading)
        detail.alignment = .right
        detail.frame = NSRect(x: 158, y: 15, width: bounds.width - 172, height: 19)
        addSubview(detail)
        // Three fixed columns keep the keys still as samples change.
        let starts: [CGFloat] = [94, 180, 262, bounds.width - 8]
        for i in labels.indices {
            let x = starts[i]
            let width = starts[i + 1] - x - 4
            let dot = NSImageView(image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)!)
            dot.contentTintColor = colors[i]
            dot.frame = NSRect(x: x + 2, y: 45, width: 8, height: 8)
            dot.setAccessibilityElement(false)
            addSubview(dot)
            let label = ReadingLabel(labels[i], font: .systemFont(ofSize: 11.5))
            label.frame = NSRect(x: x + 13, y: 40, width: width - 13, height: 18)
            label.show(labels[i], fonts: fonts, fit: true)
            label.identifier = .init("legendLabel")
            addSubview(label)
            values[i].frame = NSRect(x: x, y: 58, width: width, height: 19)
            values[i].identifier = .init("legendValue")
            values[i].setAccessibilityLabel(labels[i])
            addSubview(values[i])
        }
        #if APP_STORE
        chart.frame = NSRect(x: 14, y: 94, width: bounds.width - 28, height: 124)
        addSubview(chart)
        #else
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 15, y: listTop + CGFloat(index) * rowHeight,
                               width: bounds.width - 30, height: rowHeight)
            addSubview(row)
        }
        status.frame = NSRect(x: 0, y: listTop + (listHeight / 2).rounded(.down) - 12, width: bounds.width, height: 22)
        status.alignment = .center
        status.show(language.sampling, fonts: fonts)
        addSubview(status)
        toolTip = language.readableOnly
        #endif
    }

    required init?(coder: NSCoder) { nil }

    func update(percent value: Int, parts: [UInt64], total: UInt64, values text: [String], detail capacity: String = "") {
        percent.show("\(value)%", fonts: fonts, fit: true)
        detail.show(capacity, fonts: fonts, fit: true)
        ring.fractions = parts.map { CGFloat($0) / CGFloat(total) }
        for (field, value) in zip(values, text) { field.show(value, fonts: fonts, fit: true) }
    }

    #if !APP_STORE
    func show(_ readings: [ProcessReading], format: (Double) -> String) {
        status.isHidden = !readings.isEmpty
        if readings.isEmpty { status.show(noProcesses, fonts: fonts) }
        for (index, row) in rows.enumerated() {
            row.isHidden = index >= readings.count
            guard !row.isHidden else { continue }
            let reading = readings[index]
            let duplicate = readings.contains { $0.pid != reading.pid && $0.name == reading.name }
            row.update(reading, value: format(reading.value), showPID: duplicate, fonts: fonts)
        }
    }
    #endif
}

#if !APP_STORE
private final class ProcessRow: NSView {
    private let icon = NSImageView()
    private let name = ReadingLabel("", font: .systemFont(ofSize: 13))
    private let pid = ReadingLabel("", font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                                     color: .secondaryLabelColor)
    private let value = ReadingLabel("", font: .monospacedDigitSystemFont(ofSize: 13, weight: .medium))
    private var appPath: String?

    init() {
        super.init(frame: .zero)
        isHidden = true
        icon.frame = NSRect(x: 0, y: 3, width: 21, height: 21)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .secondaryLabelColor
        icon.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        name.frame.size.height = 17
        pid.frame.size.height = 16
        value.frame.size.height = 18
        value.alignment = .right
        name.lineBreakMode = .byTruncatingMiddle
        for view in [icon, name, pid, value] { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }

    func update(_ reading: ProcessReading, value text: String, showPID: Bool, fonts: ReadingFonts) {
        if appPath != reading.appPath {
            appPath = reading.appPath
            if let appPath {
                icon.image = NSWorkspace.shared.icon(forFile: appPath)
            } else {
                icon.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
            }
        }
        name.show(reading.name, fonts: fonts)
        pid.show(showPID ? String(reading.pid) : "", fonts: fonts)
        value.show(text, fonts: fonts)
        toolTip = "\(reading.name) · PID \(reading.pid)"
        let valueWidth = max(58, value.intrinsicContentSize.width + 5)
        value.frame = NSRect(x: bounds.width + 2 - valueWidth, y: 5, width: valueWidth, height: 18)
        let pidWidth = showPID ? pid.intrinsicContentSize.width + 5 : 0
        let available = value.frame.minX - 38 - pidWidth
        let nameWidth = showPID ? min(name.intrinsicContentSize.width + 6, available) : available
        name.frame = NSRect(x: 28, y: 5, width: nameWidth, height: 17)
        pid.frame = NSRect(x: name.frame.maxX + 3, y: 5, width: pidWidth, height: 16)
    }
}
#endif

private final class BreakdownRing: NSView {
    var colors = [NSColor]()
    var fractions = [CGFloat]() {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let line: CGFloat = 6
        let track = bounds.insetBy(dx: line / 2, dy: line / 2)
        context.setLineWidth(line)
        NSColor.quaternaryLabelColor.setStroke()
        context.strokeEllipse(in: track)
        // The unfilled arc represents available RAM. CPU includes its own idle segment.
        var start = CGFloat.pi / 2
        for (color, fraction) in zip(colors, fractions) where fraction > 0 {
            let end = start - fraction * 2 * .pi
            color.setStroke()
            context.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: track.width / 2,
                           startAngle: start, endAngle: end, clockwise: true)
            context.strokePath()
            start = end
        }
    }
}
