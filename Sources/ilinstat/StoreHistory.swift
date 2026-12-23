#if APP_STORE
import AppKit

/// A snapshot is ordered from oldest to newest. CPU and RAM can have different
/// cadences, so each has its own window and monotonically increasing sample count.
struct StoreHistory {
    static let capacity = 60
    private(set) var cpu: [CPUUsage] = []
    private(set) var ram: [MemoryUsage] = []
    private(set) var cpuCount = 0
    private(set) var ramCount = 0

    mutating func append(cpu: CPUUsage? = nil, ram: MemoryUsage? = nil) {
        if let cpu, cpu.total > 0 {
            if self.cpu.count == Self.capacity { self.cpu.removeFirst() }
            self.cpu.append(cpu)
            cpuCount += 1
        }
        if let ram, ram.total > 0 {
            if self.ram.count == Self.capacity { self.ram.removeFirst() }
            self.ram.append(ram)
            ramCount += 1
        }
    }
}

/// Horizontal spacing represents consecutive samples, not elapsed wall time.
/// Both plots keep the same 0–100% scale even when the machine is nearly idle.
final class HistoryChart: NSView {
    private let language: AppLanguage
    private let fonts: ReadingFonts
    private let color: NSColor
    private var values: [Double] = []
    private var caption = ""
    private var peak = ""

    init(title: String, color: NSColor, language: AppLanguage, fonts: ReadingFonts) {
        self.language = language
        self.fonts = fonts
        self.color = color
        super.init(frame: .zero)
        identifier = .init("\(title)History")
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(language.text("\(title) history", "\(title) 走勢", "\(title) 走势"))
        update([])
    }

    required init?(coder: NSCoder) { nil }

    func update(_ percentages: [Double]) {
        values = percentages
        if let last = values.last, let high = values.max() {
            let count = values.count
            caption = language.text(count == 1 ? "1 sample" : "Last \(count) samples",
                                    "最近 \(count) 次取樣", "最近 \(count) 次采样")
            peak = language.text("Peak", "峰值") + " " + DashboardFormat.cpu(high)
            let current = language.text("Latest", "最新") + " " + DashboardFormat.cpu(last)
            setAccessibilityValue([caption, current, peak].joined(separator: ", "))
        } else {
            caption = language.sampling
            peak = ""
            setAccessibilityValue(caption)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        func label(_ text: String, at point: NSPoint, width: CGFloat, right: Bool = false, axis: Bool = false) {
            let base = NSFont.monospacedDigitSystemFont(ofSize: axis ? 10 : 12, weight: axis ? .regular : .medium)
            let value = NSMutableAttributedString(attributedString:
                fonts.attributed(text, base: base, maxWidth: width, maxHeight: axis ? 16 : 20))
            value.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor,
                               range: NSRange(location: 0, length: value.length))
            let size = value.size()
            value.draw(at: NSPoint(x: point.x - (right ? size.width : 0), y: point.y - size.height / 2))
        }
        let header = bounds.maxY - 10
        label(caption, at: NSPoint(x: 0, y: header), width: bounds.width * 0.6)
        if !peak.isEmpty {
            label(peak, at: NSPoint(x: bounds.maxX, y: header), width: bounds.width * 0.4, right: true)
        }
        let plot = bounds.insetBy(dx: 0, dy: 8)
        let left: CGFloat = 39
        let right = plot.maxX - 6
        let height = plot.height - 25
        for tick in [0, 50, 100] {
            let y = plot.minY + height * CGFloat(tick) / 100
            label("\(tick)%", at: NSPoint(x: left - 7, y: y), width: left - 7, right: true, axis: true)
            let rule = NSBezierPath()
            rule.move(to: NSPoint(x: left, y: y))
            rule.line(to: NSPoint(x: right, y: y))
            rule.lineWidth = 0.75
            if tick == 50 { rule.setLineDash([3, 3], count: 2, phase: 0) }
            NSColor.separatorColor.setStroke()
            rule.stroke()
        }
        guard !values.isEmpty else { return }
        let step = (right - left) / CGFloat(max(1, values.count - 1))
        let line = NSBezierPath()
        for (index, value) in values.enumerated() {
            let point = NSPoint(x: right - CGFloat(values.count - 1 - index) * step,
                                y: plot.minY + height * CGFloat(value) / 100)
            if index == 0 { line.move(to: point) }
            else { line.line(to: point) }
        }
        if values.count > 1, let fill = line.copy() as? NSBezierPath {
            fill.line(to: NSPoint(x: right, y: plot.minY))
            fill.line(to: NSPoint(x: left, y: plot.minY))
            fill.close()
            NSGradient(starting: color.withAlphaComponent(0.02), ending: color.withAlphaComponent(0.22))?
                .draw(in: fill, angle: 90)
            color.setStroke()
            line.lineWidth = 2
            line.lineJoinStyle = .round
            line.stroke()
        }
        let end = NSRect(origin: line.currentPoint, size: .zero)
        color.withAlphaComponent(0.18).setFill()
        NSBezierPath(ovalIn: end.insetBy(dx: -6, dy: -6)).fill()
        color.setFill()
        NSBezierPath(ovalIn: end.insetBy(dx: -3, dy: -3)).fill()
    }
}
#endif
