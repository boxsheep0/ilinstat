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

final class DashboardView: NSView {
    private let cpu = UsageSection(title: "CPU", symbol: "cpu", labels: ["使用者", "系統", "閒置"],
                                   colors: [.systemBlue, .systemOrange, .tertiaryLabelColor])
    private let ram = UsageSection(title: "RAM", symbol: "memorychip", labels: ["App", "鎖定", "壓縮"],
                                   colors: [.systemBlue, .systemOrange, .systemTeal])
    private let options: NSMenu
    override var isFlipped: Bool { true }

    init(options: NSMenu) {
        self.options = options
        let width = UsageSection.size.width + 40
        let height = UsageSection.size.height * 2 + 100
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        cpu.setFrameOrigin(NSPoint(x: 20, y: 16))
        ram.setFrameOrigin(NSPoint(x: 20, y: cpu.frame.maxY + 28))
        addSubview(cpu)
        addSubview(ram)
        for y in [cpu.frame.maxY + 13, ram.frame.maxY + 12] {
            let separator = NSBox(frame: NSRect(x: 20, y: y, width: width - 40, height: 1))
            separator.boxType = .separator
            addSubview(separator)
        }

        let activity = NSButton(title: "活動監視器", target: self, action: #selector(openActivityMonitor))
        activity.image = NSImage(systemSymbolName: "arrow.up.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
        activity.imagePosition = .imageTrailing
        activity.isBordered = false
        activity.font = .systemFont(ofSize: 12, weight: .medium)
        activity.contentTintColor = .labelColor
        activity.sizeToFit()
        activity.frame = NSRect(x: 18, y: height - 36, width: activity.frame.width + 6, height: 24)
        addSubview(activity)

        let more = NSButton(image: NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: "選項")!,
                            target: self, action: #selector(showOptions))
        more.isBordered = false
        more.contentTintColor = .labelColor
        more.frame = NSRect(x: width - 43, y: height - 37, width: 26, height: 26)
        more.toolTip = "選項"
        more.setAccessibilityLabel("選項")
        addSubview(more)
    }

    required init?(coder: NSCoder) { nil }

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

    func update(processes: ProcessRanking) {
        if let rows = processes.cpu { cpu.show(rows, format: DashboardFormat.cpu) }
        ram.show(processes.ram, format: DashboardFormat.memory)
    }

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

@MainActor
private func dashboardLabel(_ text: String, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = font
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    field.maximumNumberOfLines = 1
    return field
}

private final class UsageSection: NSView {
    static let size = NSSize(width: 324, height: 199)
    override var isFlipped: Bool { true }

    private let percent = dashboardLabel("–", font: .monospacedDigitSystemFont(ofSize: 21, weight: .semibold))
    private let detail = dashboardLabel("", font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular),
                                        color: .secondaryLabelColor)
    private let meter = Meter()
    private let legend: [NSTextField]
    private let labels: [String]
    private let rows = (0..<5).map { _ in ProcessRow() }
    private let status = dashboardLabel("取樣中…", font: .systemFont(ofSize: 13), color: .secondaryLabelColor)

    init(title: String, symbol: String, labels: [String], colors: [NSColor]) {
        self.labels = labels
        legend = labels.map { dashboardLabel($0 + "  –", font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular)) }
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)
        let width = bounds.width
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 16, weight: .medium)
        icon.frame = NSRect(x: 0, y: 3, width: 21, height: 21)
        addSubview(icon)
        let heading = dashboardLabel(title, font: .systemFont(ofSize: 16, weight: .semibold))
        heading.frame = NSRect(x: 26, y: 3, width: 64, height: 22)
        addSubview(heading)
        percent.frame = NSRect(x: width - 78, y: 0, width: 80, height: 28)
        percent.alignment = .right
        addSubview(percent)
        detail.alignment = .right
        addSubview(detail)
        meter.frame = NSRect(x: 0, y: 34, width: width, height: 8)
        meter.colors = colors
        addSubview(meter)
        for index in legend.indices {
            let label = legend[index]
            let dot = NSImageView(image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)!)
            dot.contentTintColor = colors[index]
            dot.frame = NSRect(x: 0, y: 53, width: 8, height: 8)
            addSubview(dot)
            addSubview(label)
            dots.append(dot)
        }
        layoutLegend()
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 0, y: 74 + index * 25, width: Int(width), height: 25)
            addSubview(row)
        }
        status.frame = NSRect(x: 0, y: 124, width: width, height: 22)
        status.alignment = .center
        addSubview(status)
        toolTip = "只列出可讀取的程序"
    }

    required init?(coder: NSCoder) { nil }

    private var dots: [NSImageView] = []

    private func layoutLegend() {
        for (i, field) in legend.enumerated() {
            field.sizeToFit()
            let width = field.frame.width + 11
            let x = ((bounds.width - width) * CGFloat(i) / 2).rounded()
            dots[i].setFrameOrigin(NSPoint(x: x, y: 53))
            field.setFrameOrigin(NSPoint(x: x + 11, y: 48))
        }
    }

    func update(percent value: Int, parts: [UInt64], total: UInt64, values: [String], detail text: String = "") {
        percent.stringValue = "\(value)%"
        detail.stringValue = text
        detail.frame = NSRect(x: 90, y: 7, width: bounds.width - 98 - percent.intrinsicContentSize.width, height: 18)
        meter.fractions = parts.map { CGFloat($0) / CGFloat(total) }
        for index in legend.indices {
            legend[index].stringValue = "\(labels[index])  \(values[index])"
        }
        layoutLegend()
    }

    func show(_ readings: [ProcessReading], format: (Double) -> String) {
        status.isHidden = !readings.isEmpty
        if readings.isEmpty { status.stringValue = "暫無程序資料" }
        for (index, row) in rows.enumerated() {
            row.isHidden = index >= readings.count
            guard !row.isHidden else { continue }
            let reading = readings[index]
            let duplicate = readings.contains { $0.pid != reading.pid && $0.name == reading.name }
            row.update(reading, value: format(reading.value), showPID: duplicate)
        }
    }
}

private final class ProcessRow: NSView {
    private let icon = NSImageView()
    private let name = dashboardLabel("", font: .systemFont(ofSize: 13))
    private let pid = dashboardLabel("", font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                                     color: .secondaryLabelColor)
    private let value = dashboardLabel("", font: .monospacedDigitSystemFont(ofSize: 13, weight: .medium))
    private var appPath: String?

    init() {
        super.init(frame: .zero)
        isHidden = true
        icon.frame = NSRect(x: 0, y: 3, width: 19, height: 19)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .secondaryLabelColor
        icon.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        value.alignment = .right
        name.lineBreakMode = .byTruncatingMiddle
        for view in [icon, name, pid, value] { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }

    func update(_ reading: ProcessReading, value text: String, showPID: Bool) {
        if appPath != reading.appPath {
            appPath = reading.appPath
            if let appPath, reading.name != "ilinstat" {
                icon.image = NSWorkspace.shared.icon(forFile: appPath)
            } else {
                let symbol = reading.name == "ilinstat" ? "waveform.path.ecg" : "gearshape"
                icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            }
        }
        name.stringValue = reading.name
        pid.stringValue = showPID ? String(reading.pid) : ""
        value.stringValue = text
        toolTip = "\(reading.name) · PID \(reading.pid)"
        let valueWidth = max(58, value.intrinsicContentSize.width + 5)
        value.frame = NSRect(x: bounds.width + 2 - valueWidth, y: 4, width: valueWidth, height: 17)
        let pidWidth = showPID ? pid.intrinsicContentSize.width + 5 : 0
        let available = value.frame.minX - 34 - pidWidth
        let nameWidth = showPID ? min(name.intrinsicContentSize.width + 6, available) : available
        name.frame = NSRect(x: 25, y: 4, width: nameWidth, height: 17)
        pid.frame = NSRect(x: name.frame.maxX + 3, y: 4, width: pidWidth, height: 16)
    }
}

private final class Meter: NSView {
    var colors = [NSColor]()
    var fractions = [CGFloat]() {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).addClip()
        NSColor.quaternaryLabelColor.setFill()
        bounds.fill()
        var x: CGFloat = 0
        for (color, fraction) in zip(colors, fractions) {
            let width = bounds.width * fraction
            color.setFill()
            NSRect(x: x, y: 0, width: width, height: bounds.height).fill()
            x += width
        }
    }
}
