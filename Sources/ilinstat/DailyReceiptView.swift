import AppKit

final class DailyReceiptView: NSView, TimelineObserver, @preconcurrency NSSharingServicePickerDelegate {
    override var isFlipped: Bool { true }
    private let timeline: ActivityTimeline
    private let receipt: DailyTicket
    private var picker: NSSharingServicePicker?

    init(language: AppLanguage, timeline: ActivityTimeline) {
        self.timeline = timeline
        receipt = DailyTicket(language: language.resolved())
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 474))
        addSubview(receipt)
        let copy = NSButton(title: language.text("Copy Image", "複製圖片", "复制图片"), target: self, action: #selector(copyTicket))
        let share = NSButton(title: language.text("Share…", "分享…"), target: self, action: #selector(shareTicket))
        share.sendAction(on: .leftMouseDown)
        for (button, symbol, x) in [(copy, "doc.on.doc", 0), (share, "square.and.arrow.up", 188)] {
            button.usePanelStyle()
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            button.imagePosition = .imageLeading
            button.frame = NSRect(x: x, y: 438, width: 180, height: 36)
            addSubview(button)
        }
        timeline.observer = self
        refreshTimeline()
    }

    required init?(coder: NSCoder) { nil }

    func refreshTimeline() { receipt.update(timeline.today()) }

    @objc private func copyTicket() {
        guard let image = receipt.snapshot() else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    @objc private func shareTicket(_ sender: NSButton) {
        guard picker == nil, let image = receipt.snapshot() else { return }
        let picker = NSSharingServicePicker(items: [image])
        self.picker = picker
        picker.delegate = self
        (window as? MenuBarPanel)?.sharingReceipt = true
        picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        (window as? MenuBarPanel)?.sharingReceipt = false
        picker = nil
    }

    func stopSharing() {
        guard let picker else { return }
        picker.close()
        (window as? MenuBarPanel)?.sharingReceipt = false
        self.picker = nil
    }
}

final class DailyTicket: NSView {
    override var isFlipped: Bool { true }
    private let ink = NSColor(srgbRed: 0.055, green: 0.296, blue: 0.276, alpha: 1)
    private let red = NSColor(srgbRed: 0.74, green: 0.207, blue: 0.085, alpha: 1)
    private let language: AppLanguage
    private let shop, title, worked, note: String
    private var date = "", elapsed = "", overtime = ""
    private var lines: [(String, String)] = []

    init(language: AppLanguage) {
        self.language = language
        shop = language.text("蘋記冰室", "蘋記冰室", "苹记冰室")
        title = language.text("Daily tally", "今日戰績", "今日战绩")
        worked = language.text("On the clock", "今日開工", "今日开工")
        note = language.text("Time for a milk tea.", "今日辛苦晒。", "今天辛苦啦。")
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 428))
        identifier = .init("dailyTicket")
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(shop + " · " + title)
    }

    required init?(coder: NSCoder) { nil }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }

    func update(_ totals: DayTotals) {
        let components = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: totals.day)
        date = String(format: "%04d.%02d.%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        elapsed = Self.duration(totals.active)
        overtime = Self.duration(totals.overtime)
        lines = [
            (language.text("Peak CPU", "CPU 峰值"), totals.peakCPU.map { "\($0)%" } ?? "–"),
            (language.text("Peak RAM", "RAM 峰值"), totals.peakRAM.map { "\($0)%" } ?? "–"),
            (language.text("Desks flipped", "打工仔掀枱", "打工人掀桌"), "× \(totals.flips)"),
            (language.text("Sweaty cats", "貓咪冒汗", "猫咪冒汗"), "× \(totals.sweats)")
        ]
        let rows = lines.map { "\($0.0)  \($0.1)" }
        setAccessibilityValue(([date, worked + " " + elapsed] + rows + ["OT " + overtime, note]).joined(separator: "\n"))
        toolTip = language.text("Desk flip at 96% CPU · Cat sweat at critical heat · OT at 80% CPU",
                                "CPU 達 96% 掀枱 · 過熱冒汗 · CPU 達 80% 計 OT",
                                "CPU 达到 96% 掀桌 · 过热冒汗 · CPU 达到 80% 计 OT")
        needsDisplay = true
    }

    /// A flattened 3× image, with no window chrome, process names, or live sharing session.
    func snapshot() -> NSImage? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width) * 3,
            pixelsHigh: Int(bounds.height) * 3, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let context = graphics.cgContext
        context.translateBy(x: 0, y: bounds.height * 3)
        context.scaleBy(x: 3, y: -3)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(bounds)
        let image = NSImage(size: bounds.size)
        bitmap.size = bounds.size
        image.addRepresentation(bitmap)
        return image
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).addClip()
        NSColor(srgbRed: 0.76, green: 0.87, blue: 0.82, alpha: 1).setFill()
        bounds.fill()
        NSColor.white.withAlphaComponent(0.62).setFill()
        for i in stride(from: 0, to: 428, by: 44) {
            NSRect(x: i, y: 0, width: 2, height: 428).fill()
            NSRect(x: 0, y: i, width: 368, height: 2).fill()
        }
        context.translateBy(x: 40, y: 24)
        let paper = NSBezierPath()
        paper.move(to: .zero)
        for i in stride(from: 0, to: 288, by: 12) {
            paper.line(to: NSPoint(x: i + 6, y: -5))
            paper.line(to: NSPoint(x: i + 12, y: 0))
        }
        paper.line(to: NSPoint(x: 288, y: 380))
        for i in stride(from: 288, to: 0, by: -12) {
            paper.line(to: NSPoint(x: i - 6, y: 385))
            paper.line(to: NSPoint(x: i - 12, y: 380))
        }
        paper.close()
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -6), blur: 13, color: ink.withAlphaComponent(0.26).cgColor)
        NSColor(srgbRed: 1, green: 0.992, blue: 0.957, alpha: 1).setFill()
        paper.fill()
        context.restoreGState()

        func text(_ string: String, _ y: CGFloat, _ font: NSFont, _ align: NSTextAlignment = .left,
                  x: CGFloat = 22, width: CGFloat = 244, color: NSColor? = nil, tracking: CGFloat = 0) {
            let style = NSMutableParagraphStyle()
            style.alignment = align
            style.lineBreakMode = .byTruncatingTail
            (string as NSString).draw(in: NSRect(x: x, y: y, width: width, height: 38),
                                      withAttributes: [.font: font, .foregroundColor: color ?? ink,
                                                       .paragraphStyle: style, .kern: tracking])
        }
        text(shop, 14, NSFont(name: "SongtiTC-Black", size: 28) ?? .systemFont(ofSize: 27, weight: .heavy), tracking: 4)
        context.saveGState()
        context.translateBy(x: 229, y: 36)
        context.rotate(by: -.pi / 25)
        red.setStroke()
        let stamp = NSBezierPath(roundedRect: NSRect(x: -39, y: -15, width: 78, height: 30), xRadius: 5, yRadius: 5)
        stamp.lineWidth = 1.6
        stamp.stroke()
        text(title, -9, .systemFont(ofSize: 13.5, weight: .bold), .center, x: -39, width: 78, color: red)
        context.restoreGState()

        let small = NSFont.monospacedSystemFont(ofSize: 12, weight: .medium)
        text("ILINSTAT", 56, small, tracking: 2)
        text(date, 56, small, .right, tracking: 1)
        ink.setStroke()
        for y: CGFloat in [82, 137, 266, 320] {
            let rule = NSBezierPath()
            rule.move(to: NSPoint(x: 22, y: y))
            rule.line(to: NSPoint(x: 266, y: y))
            rule.setLineDash([4, 3], count: 2, phase: 0)
            rule.stroke()
        }
        let big = NSFont.monospacedSystemFont(ofSize: 21, weight: .bold)
        text(worked, 100, .systemFont(ofSize: 14.5, weight: .semibold))
        text(elapsed, 96, big, .right)
        for (i, item) in lines.enumerated() {
            let y = CGFloat(149 + i * 28)
            text(item.0, y, .systemFont(ofSize: 14, weight: .medium))
            text(item.1, y, .monospacedSystemFont(ofSize: 14, weight: .semibold), .right)
        }
        text("OT", 279, big, color: red)
        text(overtime, 279, big, .right, color: red)
        text(note, 337, .systemFont(ofSize: 16, weight: .bold), .center, tracking: language == .english ? 0 : 2)
    }
}
