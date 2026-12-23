import AppKit

@MainActor
final class CafeView: NSView {
    override var isFlipped: Bool { true }
    private let language: AppLanguage
    private let receipt: CafeReceipt
    private let choices: NSSegmentedControl
    private var live = ProcessInfo.processInfo.thermalState

    init(language: AppLanguage) {
        self.language = language
        receipt = CafeReceipt(language: language)
        let labels = [language.text("Live", "即時", "实时")] + ThermalLabels.states.map(language.thermalLabel)
        choices = NSSegmentedControl(labels: labels, trackingMode: .selectOne, target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 474))
        addSubview(receipt)
        choices.identifier = .init("cafeHeat")
        choices.setAccessibilityLabel(language.text("Preview the menu", "預覽餐單", "预览菜单"))
        choices.frame = NSRect(x: 4, y: 438, width: 360, height: 32)
        choices.segmentDistribution = .fillEqually
        if #available(macOS 26.0, *) { choices.borderShape = .capsule }
        choices.selectedSegment = 0
        choices.target = self
        choices.action = #selector(selectDish)
        addSubview(choices)
        update(thermal: live, ranking: nil)
    }

    required init?(coder: NSCoder) { nil }

    func update(thermal: ProcessInfo.ThermalState, ranking: ProcessRanking?) {
        if thermal != live || choices.image(forSegment: 0) == nil {
            live = thermal
            let icon = ThermalGlyph.image(for: live)
            icon.size = NSSize(width: 16, height: 15)
            icon.accessibilityDescription = language.thermalLabel(live)
            choices.setImage(icon, forSegment: 0)
            choices.setToolTip(language.thermalLabel(live), forSegment: 0)
        }
        receipt.update(chef: ranking?.cpu?.first, guest: ranking?.ram.first)
        selectDish()
    }

    @objc private func selectDish() {
        let index = choices.selectedSegment - 1
        let preview = ThermalLabels.states.indices.contains(index)
        receipt.show(preview ? ThermalLabels.states[index] : live, preview: preview)
    }
}

private final class CafeReceipt: NSView {
    override var isFlipped: Bool { true }
    private let language: AppLanguage
    private let shop, number, chef, guest, total: String
    private var chefName = "–", guestName = "–", cpu = "–", ram = "–"
    private var heat = "", dish = "", note = ""
    private var isPreview = false
    private var illustration: NSImage?
    private let ink = NSColor(srgbRed: 0.086, green: 0.302, blue: 0.286, alpha: 1)
    private let red = NSColor(srgbRed: 0.714, green: 0.208, blue: 0.106, alpha: 1)

    init(language: AppLanguage) {
        self.language = language.resolved()
        shop = language.text("蘋記冰室", "蘋記冰室", "苹记冰室")
        chef = language.text("Chef", "主廚", "主厨")
        guest = language.text("Hog", "霸位", "占座")
        total = language.text("Total", "合計", "合计")
        // One ticket per visit. Sample updates change only the order and the two regulars.
        let time = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        number = String(format: "ILINSTAT  ·  NO. %02d%02d%02d", time.hour ?? 0, time.minute ?? 0, time.second ?? 0)
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 428))
        identifier = .init("cafeReceipt")
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(shop)
    }

    required init?(coder: NSCoder) { nil }

    func update(chef: ProcessReading?, guest: ProcessReading?) {
        let chefName = chef?.name ?? "–"
        let guestName = guest?.name ?? "–"
        #if APP_STORE
        let cpu = chef.map { "\(Int($0.value))%" } ?? "–"
        #else
        let cpu = chef.map { DashboardFormat.cpu($0.value) + " CPU" } ?? "–"
        #endif
        let ram = guest.map { DashboardFormat.memory($0.value) } ?? "–"
        guard chefName != self.chefName || guestName != self.guestName || cpu != self.cpu || ram != self.ram else { return }
        self.chefName = chefName
        self.guestName = guestName
        self.cpu = cpu
        self.ram = ram
        let names = [chef?.name, guest?.name].compactMap { $0 }
        toolTip = names.isEmpty ? nil : names.joined(separator: "\n")
        needsDisplay = true
    }

    func show(_ state: ProcessInfo.ThermalState, preview: Bool) {
        let prefix = preview ? language.text("Preview · ", "預覽 · ", "预览 · ") : ""
        let index = ThermalLabels.states.firstIndex(of: state)
        let caption = prefix + language.thermalLabel(state) + (index.map { "   /   0\($0 + 1)" } ?? "")
        guard caption != heat else { return }
        isPreview = preview
        heat = caption
        dish = switch state {
        case .nominal: language.text("Iced lemon tea", "凍檸茶", "冻柠茶")
        case .fair: language.text("Silk-stocking milk tea", "絲襪奶茶", "丝袜奶茶")
        case .serious: language.text("Pineapple bun & butter", "菠蘿油", "菠萝油")
        case .critical: language.text("Claypot sausage rice", "臘腸煲仔飯", "腊肠煲仔饭")
        @unknown default: "–"
        }
        note = switch state {
        case .nominal: language.text("Less ice, more idle time", "少冰，多啲空閒", "少冰，多点空闲")
        case .fair: language.text("On your electricity bill", "已計入電費單", "已计入电费单")
        case .serious: language.text("Butter melted. Dig in!", "牛油已溶，趁熱食", "黄油化了，趁热吃")
        case .critical: language.text("Kitchen closed. Let it cool.", "熄火，畀部機唞吓", "关火，让电脑歇歇")
        @unknown default: ""
        }
        illustration = index.flatMap { Bundle.main.url(forResource: "dish-\($0)", withExtension: "png") }
            .flatMap { NSImage(contentsOf: $0) }
        needsDisplay = true
    }

    override func accessibilityValue() -> Any? {
        [heat, dish, "\(chef) \(chefName) \(cpu)", "\(guest) \(guestName) \(ram)", "\(total) HK$ 0.00", note]
            .joined(separator: "\n")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).addClip()
        NSColor(srgbRed: 0.828, green: 0.89, blue: 0.86, alpha: 1).setFill()
        bounds.fill()
        NSColor.white.withAlphaComponent(0.62).setFill()
        for i in stride(from: 0, to: 428, by: 46) {
            NSRect(x: i, y: 0, width: 2, height: 428).fill()
            NSRect(x: 0, y: i, width: 368, height: 2).fill()
        }

        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: .pi / 90)
        context.translateBy(x: -144, y: -186)
        drawPaper(context)
        drawOrder()
    }

    private func drawPaper(_ context: CGContext) {
        let paper = NSBezierPath()
        paper.move(to: .zero)
        for i in stride(from: 0, to: 288, by: 12) {
            paper.line(to: NSPoint(x: i + 6, y: -6))
            paper.line(to: NSPoint(x: i + 12, y: 0))
        }
        paper.line(to: NSPoint(x: 288, y: 372))
        for i in stride(from: 288, to: 0, by: -12) {
            paper.line(to: NSPoint(x: i - 6, y: 378))
            paper.line(to: NSPoint(x: i - 12, y: 372))
        }
        paper.close()
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -6), blur: 13, color: ink.withAlphaComponent(0.21).cgColor)
        NSColor(srgbRed: 1, green: 0.992, blue: 0.957, alpha: 1).setFill()
        paper.fill()
        context.restoreGState()
        context.setStrokeColor(ink.cgColor)
        context.setLineDash(phase: 0, lengths: [4, 3])
        for y: CGFloat in [76, 229, 290] {
            context.move(to: CGPoint(x: 20, y: y))
            context.addLine(to: CGPoint(x: 268, y: y))
        }
        context.strokePath()
    }

    private func drawOrder() {
        func line(_ text: String, _ y: CGFloat, _ font: NSFont, x: CGFloat = 20, width: CGFloat = 248,
                  align: NSTextAlignment = .center, tracking: CGFloat = 0, color: NSColor? = nil) {
            let style = NSMutableParagraphStyle()
            style.alignment = align
            style.lineBreakMode = .byTruncatingMiddle
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: color ?? ink, .paragraphStyle: style, .kern: tracking
            ]
            (text as NSString).draw(in: NSRect(x: x, y: y, width: width, height: 40), withAttributes: attrs)
        }
        let title = NSFont(name: "SongtiTC-Black", size: 29) ?? .systemFont(ofSize: 28, weight: .heavy)
        line(shop, 13, title, tracking: 4)
        line(number, 53, .monospacedSystemFont(ofSize: 11, weight: .medium), tracking: 1)
        line(heat, 85, .systemFont(ofSize: 13, weight: .medium), color: isPreview ? red : ink)
        illustration?.draw(in: NSRect(x: 75, y: 102, width: 138, height: 92), from: .zero,
                           operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        line(dish, 196, .systemFont(ofSize: 18, weight: .bold))

        let font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .medium)
        func staff(_ role: String, _ name: String, _ value: String, at y: CGFloat) {
            let valueWidth = ceil((value as NSString).size(withAttributes: [.font: font]).width) + 2
            line(role, y, font, width: 37, align: .left)
            line(name, y, font, x: 61, width: 200 - valueWidth, align: .left)
            line(value, y, font, align: .right)
        }
        staff(chef, chefName, cpu, at: 241)
        staff(guest, guestName, ram, at: 263)
        let price = NSFont.monospacedSystemFont(ofSize: 18, weight: .bold)
        line(total, 302, price, align: .left)
        line("HK$ 0.00", 302, price, align: .right)
        line(note, 338, .systemFont(ofSize: 14, weight: .bold), tracking: language == .english ? 0 : 1.6, color: red)
    }
}
