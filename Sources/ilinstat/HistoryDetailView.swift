import AppKit

/// The graph and event log share a wall clock. A process sample has its
/// own timestamp; it is never attributed to the nearest CPU or memory spike.
final class HistoryDetailView: NSView, TimelineObserver, NSTableViewDataSource, NSTableViewDelegate {
    override var isFlipped: Bool { true }
    private let cpu: Bool
    private let language: AppLanguage
    private let timeline: ActivityTimeline
    private let onBack: () -> Void
    private let plot: TimelinePlot
    private let latest = NSTextField(labelWithString: "")
    private let peak = NSTextField(labelWithString: "")
    private let peakTime = NSTextField(labelWithString: "")
    private let events = NSTextField(labelWithString: "")
    private let empty = NSTextField(labelWithString: "")
    private let table = NSTableView()
    private let currentHeat = NSTextField(labelWithString: "")
    private let clock: DateFormatter = {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "HH:mm:ss"
        return clock
    }()
    private struct Event {
        let date: Date
        let label: String
        let value: String
        let state: ProcessInfo.ThermalState?
    }
    private var rows = [Event]()

    init(cpu: Bool, language: AppLanguage, timeline: ActivityTimeline, onBack: @escaping () -> Void) {
        self.cpu = cpu
        self.language = language
        self.timeline = timeline
        self.onBack = onBack
        plot = TimelinePlot(cpu: cpu, language: language)
        super.init(frame: NSRect(x: 0, y: 0, width: PanelStyle.width, height: 450))
        identifier = .init(cpu ? "cpuTimeline" : "ramTimeline")
        let back = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: language.dashboard)!,
                            target: self, action: #selector(goBack))
        back.usePanelStyle(circular: true)
        back.toolTip = language.dashboard
        back.setAccessibilityLabel(language.dashboard)
        back.frame = NSRect(x: 14, y: 13, width: 36, height: 36)
        addSubview(back)
        let name = cpu ? "CPU" : "RAM"
        let title = NSTextField(labelWithString: name + language.text(" · Last 15 min", " · 最近 15 分鐘", " · 最近 15 分钟"))
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.frame = NSRect(x: 61, y: 20, width: 204, height: 22)
        addSubview(title)
        latest.alignment = .right
        latest.font = .monospacedDigitSystemFont(ofSize: 17, weight: .semibold)
        latest.frame = NSRect(x: 260, y: 19, width: 110, height: 24)
        latest.setAccessibilityLabel(name)
        addSubview(latest)
        addSubview(PanelStyle.group(in: NSRect(x: 12, y: 60, width: 368, height: 204)))
        peak.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        peak.frame = NSRect(x: 25, y: 72, width: 210, height: 20)
        addSubview(peak)
        peakTime.alignment = .right
        peakTime.textColor = .secondaryLabelColor
        peakTime.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        peakTime.frame = NSRect(x: 236, y: 73, width: 131, height: 20)
        addSubview(peakTime)
        plot.frame = NSRect(x: 26, y: 100, width: 340, height: 152)
        addSubview(plot)

        events.font = .systemFont(ofSize: 13, weight: .semibold)
        events.frame = NSRect(x: 24, y: 279, width: 255, height: 20)
        addSubview(events)
        currentHeat.frame = NSRect(x: 282, y: 279, width: 82, height: 20)
        currentHeat.font = .systemFont(ofSize: 13, weight: .medium)
        currentHeat.alignment = .right
        currentHeat.setAccessibilityLabel(language.thermal)
        addSubview(currentHeat)
        let scroll = NSScrollView(frame: NSRect(x: 16, y: 304, width: 360, height: 129))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        table.headerView = nil
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.rowHeight = 25
        table.selectionHighlightStyle = .none
        table.style = .plain
        table.allowsColumnResizing = false
        let column = NSTableColumn(identifier: .init("timelineEvents"))
        column.width = scroll.contentSize.width
        table.addTableColumn(column)
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        addSubview(scroll)
        empty.frame = NSRect(x: 24, y: 314, width: 345, height: 30)
        empty.textColor = .secondaryLabelColor
        empty.stringValue = language.text("No changes in this window", "這段時間沒有變化", "这段时间没有变化")
        addSubview(empty)
        timeline.observer = self
        refreshTimeline()
    }

    required init?(coder: NSCoder) { nil }
    @objc private func goBack() { onBack() }

    func refreshTimeline() {
        let now = Date()
        let start = now.addingTimeInterval(-ActivityTimeline.window)
        let points = (cpu ? timeline.cpu : timeline.ram).filter { $0.date >= start }
        latest.stringValue = points.last.map { DashboardFormat.cpu($0.percent) } ?? "–"
        let high = points.max { $0.percent < $1.percent }
        if let high {
            peak.stringValue = language.text("Peak ", "峰值 ") + DashboardFormat.cpu(high.percent)
            peakTime.stringValue = clock.string(from: high.date)
        } else {
            peak.stringValue = language.sampling
            peakTime.stringValue = ""
        }
        let spans = timeline.thermal.filter { $0.end >= start }
        plot.update(points: points, spans: spans, peak: high, now: now)
        rows = spans.compactMap { span in
            guard span.start >= start else { return nil }
            return Event(date: span.start, label: language.thermal, value: language.thermalLabel(span.state),
                         state: span.state)
        }
        currentHeat.stringValue = spans.last.map { language.thermalLabel($0.state) } ?? "–"
        events.stringValue = language.text("Thermal changes", "熱況變化", "发热变化")
        #if !APP_STORE
        if timeline.recordsProcesses {
            let title = cpu ? "CPU" : "RAM"
            events.stringValue += language.text(" · \(title) leaders", " · \(title) 榜首")
            for sample in timeline.leaders where sample.date >= start {
                let entry = cpu ? sample.cpu : sample.ram
                let name = entry?.name ?? language.text("No reading", "未採到", "未采到")
                let value = entry.map { cpu ? DashboardFormat.cpu($0.value) : DashboardFormat.memory($0.value) } ?? "–"
                rows.append(Event(date: sample.date, label: name, value: value, state: nil))
            }
        }
        #endif
        rows.sort { $0.date > $1.date }
        table.setAccessibilityLabel(events.stringValue)
        table.reloadData()
        empty.isHidden = !rows.isEmpty
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row) else { return nil }
        let event = rows[row]
        let id = NSUserInterfaceItemIdentifier("event")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? TimelineRow ?? TimelineRow()
        cell.identifier = id
        cell.display(clock.string(from: event.date), event.label, event.value, state: event.state)
        return cell
    }
}

private final class TimelineRow: NSTableCellView {
    private let time = NSTextField(labelWithString: "")
    private let name = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 360, height: 25))
        time.frame = NSRect(x: 6, y: 3, width: 72, height: 18)
        name.frame = NSRect(x: 82, y: 3, width: 171, height: 18)
        value.frame = NSRect(x: 257, y: 3, width: 88, height: 18)
        time.textColor = .secondaryLabelColor
        value.alignment = .right
        for field in [time, name, value] {
            field.font = .monospacedDigitSystemFont(ofSize: field === time ? 12 : 13, weight: .regular)
            field.lineBreakMode = .byTruncatingMiddle
            addSubview(field)
        }
    }

    required init?(coder: NSCoder) { nil }

    func display(_ clock: String, _ title: String, _ reading: String, state: ProcessInfo.ThermalState?) {
        time.stringValue = clock
        name.stringValue = title
        value.stringValue = reading
        value.textColor = state.map(TimelinePlot.color) ?? .labelColor
        toolTip = [clock, title, reading].joined(separator: " · ")
    }
}

/// Time runs left to right. Every segment ends at an actual sample, including before sleep.
private final class TimelinePlot: NSView {
    private let language: AppLanguage
    private let color: NSColor
    private var points = [ActivityTimeline.Point]()
    private var spans = [ActivityTimeline.ThermalSpan]()
    private var peak: ActivityTimeline.Point?
    private var now = Date()

    init(cpu: Bool, language: AppLanguage) {
        self.language = language
        color = cpu ? .systemBlue : .systemPurple
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(language.text("Last 15 minutes", "最近 15 分鐘", "最近 15 分钟"))
    }

    required init?(coder: NSCoder) { nil }

    func update(points: [ActivityTimeline.Point], spans: [ActivityTimeline.ThermalSpan],
                peak: ActivityTimeline.Point?, now: Date) {
        self.points = points
        self.spans = spans
        self.peak = peak
        self.now = now
        let history = spans.map { language.thermalLabel($0.state) }.joined(separator: " → ")
        let count = points.count
        setAccessibilityValue(language.text("\(count) readings", "\(count) 次取樣", "\(count) 次采样") + " " + history)
        needsDisplay = true
    }

    static func color(for state: ProcessInfo.ThermalState) -> NSColor {
        switch state {
        case .nominal: .systemTeal
        case .fair: .systemOrange
        case .serious: .systemRed
        case .critical: .systemPink
        @unknown default: .secondaryLabelColor
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let graph = NSRect(x: 38, y: 37, width: bounds.width - 44, height: bounds.height - 46)
        func x(_ date: Date) -> CGFloat {
            graph.maxX + graph.width * max(-1, min(0, date.timeIntervalSince(now) / ActivityTimeline.window))
        }
        func position(_ point: ActivityTimeline.Point) -> NSPoint {
            NSPoint(x: x(point.date), y: graph.minY + graph.height * point.percent / 100)
        }
        func label(_ text: String, right: CGFloat, y: CGFloat) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                                                        .foregroundColor: NSColor.secondaryLabelColor]
            let size = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: NSPoint(x: right - size.width, y: y - size.height / 2), withAttributes: attrs)
        }
        for tick in [0, 50, 100] {
            let y = graph.minY + graph.height * CGFloat(tick) / 100
            label("\(tick)%", right: graph.minX - 5, y: y)
            NSColor.separatorColor.setFill()
            NSRect(x: graph.minX, y: y, width: graph.width, height: 0.7).fill()
        }
        for tick in [15, 10, 5, 0] {
            let text = tick == 0 ? language.text("Now", "現在", "现在") : "−\(tick)m"
            label(text, right: min(graph.maxX + 2, x(now.addingTimeInterval(Double(-60 * tick))) + 14), y: 7)
        }
        for span in spans {
            Self.color(for: span.state).setFill()
            NSRect(x: x(span.start), y: 22, width: max(1, x(span.end) - x(span.start)), height: 5).fill()
        }
        color.setStroke()
        let line = NSBezierPath()
        line.lineWidth = 2
        line.lineJoinStyle = .round
        line.lineCapStyle = .round
        var previous: ActivityTimeline.Point?
        for point in points {
            if let previous, previous.segment == point.segment,
               point.date.timeIntervalSince(previous.date) <= ActivityTimeline.maxGap {
                line.line(to: position(point))
            } else {
                line.move(to: position(point))
                line.line(to: position(point))
            }
            previous = point
        }
        line.stroke()
        for marker in [peak, points.last].compactMap({ $0 }) {
            let rect = NSRect(origin: position(marker), size: .zero)
            color.withAlphaComponent(0.2).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -6, dy: -6)).fill()
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -3, dy: -3)).fill()
        }
    }
}
