import AppKit

/// A fixed sports palette keeps the track legible against either glass appearance.
private enum CupInk {
    static let turf = NSColor(srgbRed: 0.025, green: 0.23, blue: 0.19, alpha: 1)
    static let chalk = NSColor(srgbRed: 1, green: 0.98, blue: 0.88, alpha: 1)
    static let gold = NSColor(srgbRed: 1, green: 0.83, blue: 0.32, alpha: 1)
    static let silks: [NSColor] = [gold,
        NSColor(srgbRed: 0.53, green: 0.85, blue: 1, alpha: 1),
        NSColor(srgbRed: 1, green: 0.6, blue: 0.48, alpha: 1),
        NSColor(srgbRed: 0.58, green: 0.96, blue: 0.73, alpha: 1),
        NSColor(srgbRed: 0.88, green: 0.75, blue: 1, alpha: 1)]
}

final class CupView: NSView {
    override var isFlipped: Bool { true }
    private let language: AppLanguage
    private let defaults: UserDefaults
    private var cup: CPUCup
    private let lanes = (0..<5).map { CupLane(index: $0) }
    private let status = NSTextField(labelWithString: "")
    private let streak = NSTextField(labelWithString: "")
    private let best = NSTextField(labelWithString: "")
    private let replay = NSButton()

    init(language: AppLanguage, interval: Int, defaults: UserDefaults = .standard) {
        self.language = language
        self.defaults = defaults
        cup = CPUCup(score: .init(defaults: defaults))
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 474))
        let heading = NSTextField(labelWithString: language.text("Happy Valley CPU Cup", "跑碼地 CPU 盃", "跑马地 CPU 杯"))
        heading.font = NSFont(name: "Georgia-BoldItalic", size: 20) ?? .boldSystemFont(ofSize: 20)
        heading.textColor = CupInk.chalk
        heading.frame = NSRect(x: 17, y: 16, width: 256, height: 28)
        addSubview(heading)

        let tempo = NSTextField(labelWithString: language.seconds(interval))
        tempo.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        tempo.textColor = CupInk.chalk
        tempo.alignment = .right
        tempo.toolTip = language.intervals
        tempo.frame = NSRect(x: 270, y: 20, width: 80, height: 20)
        addSubview(tempo)

        status.identifier = .init("cupStatus")
        status.frame = NSRect(x: 17, y: 49, width: 334, height: 21)
        status.textColor = CupInk.gold
        status.font = .systemFont(ofSize: 14, weight: .semibold)
        status.lineBreakMode = .byTruncatingTail
        addSubview(status)
        for (i, lane) in lanes.enumerated() {
            lane.frame = NSRect(x: 12, y: 79 + CGFloat(i * 62), width: 344, height: 57)
            lane.target = self
            lane.action = #selector(selectRunner)
            addSubview(lane)
        }
        for (i, field) in [streak, best].enumerated() {
            let x = CGFloat(17 + 98 * i)
            let label = i == 0 ? language.text("Streak", "連勝", "连胜") : language.text("Best", "最佳")
            let caption = NSTextField(labelWithString: label)
            caption.textColor = CupInk.chalk.withAlphaComponent(0.85)
            caption.font = .systemFont(ofSize: 12, weight: .medium)
            caption.frame = NSRect(x: x, y: 400, width: 94, height: 18)
            addSubview(caption)
            field.identifier = .init(i == 0 ? "cupStreak" : "cupBest")
            field.setAccessibilityLabel(label)
            field.textColor = i == 0 ? CupInk.chalk : CupInk.gold
            field.font = .monospacedDigitSystemFont(ofSize: 24, weight: .bold)
            field.frame = NSRect(x: x, y: 419, width: 94, height: 32)
            addSubview(field)
        }
        replay.identifier = .init("cupReplay")
        replay.usePanelStyle()
        replay.appearance = NSAppearance(named: .darkAqua)
        replay.title = language.text("Next Race", "再嚟一場", "再来一场")
        replay.frame = NSRect(x: 216, y: 407, width: 132, height: 38)
        replay.target = self
        replay.action = #selector(nextRace)
        addSubview(replay)
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        CupInk.turf.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).fill()
        // Finish-line motif on the score slip.
        if replay.isHidden {
            CupInk.chalk.withAlphaComponent(0.26).setFill()
            for row in 0..<4 {
                for col in 0..<12 where (row + col).isMultiple(of: 2) {
                    NSRect(x: 250 + col * 8, y: 411 + row * 8, width: 8, height: 8).fill()
                }
            }
        }
    }

    func sampleWillBegin() { cup.sampleWillBegin() }

    func update(cpu: [ProcessReading]?) {
        let finished = cup.result != nil
        cup.update(cpu)
        guard !finished else { return }
        if cup.result != nil, cup.winner != nil { cup.score.save(to: defaults) }
        refresh(reveal: cup.result != nil)
    }

    func stop() {
        for lane in lanes { lane.stop() }
        cup = CPUCup(score: cup.score)
        refresh()
    }

    @objc private func selectRunner(_ lane: CupLane) {
        guard let runner = lane.runner else { return }
        cup.choose(runner.pid)
        refresh()
    }

    @objc private func nextRace() {
        cup.replay()
        refresh()
    }

    private func refresh(reveal: Bool = false) {
        let caption: String
        if let result = cup.result, let winner = cup.winner {
            let prefix: String = switch result {
            case .win: language.text("You win!", "中咗！", "猜中了！")
            case .loss: language.text("Winner", "頭馬", "冠军")
            case .upset: language.text("Upset!", "爆冷！", "爆冷！")
            case .void: ""
            }
            let number = cup.runners.firstIndex { $0.pid == winner.pid }.map { "#\($0 + 1) " } ?? ""
            #if APP_STORE
            caption = "\(prefix)  \(number)\(winner.name)   CPU \(Int(winner.value))%"
            #else
            caption = "\(prefix)  \(number)\(winner.name)   \(DashboardFormat.cpu(winner.value))"
            #endif
        } else if cup.result == .void {
            caption = language.text("No reading · Race void", "暫無讀數，今場作廢", "暂无读数，本场作废")
        } else if let pick = cup.pick, let index = cup.runners.firstIndex(where: { $0.pid == pick }) {
            let number = "#\(index + 1)"
            caption = language.text("\(number) picked · Waiting for next sample",
                                    "\(number) 已出閘，等下一次取樣", "\(number) 已出发，等待下次采样")
        } else if cup.runners.isEmpty {
            caption = cup.warmingUp ? language.sampling : language.noProcesses
        } else {
            #if APP_STORE
            caption = language.text("Guess the next CPU usage range", "猜下一次 CPU 用量落在哪一段", "猜下次 CPU 占用率落在哪一段")
            #else
            caption = language.text("Pick the next CPU leader", "點一匹，猜下一次誰跑第一", "选一匹，猜下一次谁跑第一")
            #endif
        }
        status.stringValue = caption
        status.toolTip = caption
        streak.stringValue = String(cup.score.streak)
        best.stringValue = String(cup.score.best)
        replay.isHidden = cup.result == nil
        needsDisplay = true
        for (i, lane) in lanes.enumerated() {
            let runner = i < cup.runners.count ? cup.runners[i] : nil
            let duplicate = runner.map { entry in
                cup.runners.contains { $0.pid != entry.pid && $0.name == entry.name }
            } ?? false
            lane.configure(runner, duplicate: duplicate, cup: cup, reveal: reveal)
        }
        if reveal {
            NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
                .announcement: caption, .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
    }
}

private final class CupLane: NSButton {
    override var isFlipped: Bool { true }
    private let silk: NSColor
    private let horse = Jockey()
    private(set) var runner: ProcessReading?
    private var selected = false
    private var winner = false
    private var duplicate = false
    private var reading = ""

    init(index: Int) {
        silk = CupInk.silks[index]
        super.init(frame: .zero)
        identifier = .init("cupLane\(index + 1)")
        tag = index + 1
        isBordered = false
        title = ""
        focusRingType = .exterior
        // Capture the displayed runner before a sample can reorder the list.
        sendAction(on: .leftMouseDown)
        horse.color = silk
        horse.frame = NSRect(x: 39, y: 32, width: 30, height: 18)
        horse.wantsLayer = true
        horse.setAccessibilityElement(false)
        addSubview(horse)
    }

    required init?(coder: NSCoder) { nil }

    func stop() { horse.layer?.removeAllAnimations() }

    func configure(_ entry: ProcessReading?, duplicate: Bool, cup: CPUCup, reveal: Bool) {
        runner = entry
        isHidden = entry == nil
        guard let entry else {
            toolTip = nil
            setAccessibilityLabel(nil)
            return
        }
        self.duplicate = duplicate
        isEnabled = cup.pick == nil
        selected = cup.pick == entry.pid
        winner = cup.winner?.pid == entry.pid
        let finish = cup.finish.first { $0.pid == entry.pid }
        #if APP_STORE
        let current = cup.result == nil ? entry : finish
        reading = current.flatMap { StorePlayground.matches($0) ? "\(Int($0.value))%" : nil } ?? ""
        let detail = "#\(tag)  \(entry.name)  \(reading)"
        let progress: CGFloat = winner ? 1 : 0
        #else
        let value = cup.result == nil ? entry.value : finish?.value
        reading = value.map(DashboardFormat.cpu) ?? "—"
        let detail = "#\(tag)  \(entry.name)  (PID \(entry.pid))  \(reading)"
        let progress = CGFloat((finish?.value ?? 0) / max(cup.winner?.value ?? 0, .leastNonzeroMagnitude))
        #endif
        toolTip = detail
        setAccessibilityLabel(detail)
        setAccessibilityValue(selected)
        let position = NSPoint(x: 39 + 261 * progress, y: 32)
        if reveal && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.55
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                horse.animator().setFrameOrigin(position)
            }
        } else {
            stop()
            horse.setFrameOrigin(position)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let runner else { return }
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        (selected ? CupInk.gold : CupInk.chalk).withAlphaComponent(selected ? 0.16 : 0.07).setFill()
        card.fill()
        if selected {
            CupInk.gold.setStroke()
            card.lineWidth = 1.7
            card.stroke()
        }
        silk.setFill()
        NSBezierPath(roundedRect: NSRect(x: 9, y: 11, width: 26, height: 34), xRadius: 6, yRadius: 6).fill()
        func printText(_ text: String, _ size: CGFloat, _ color: NSColor, _ rect: NSRect,
                       alignment: NSTextAlignment = .left) {
            let style = NSMutableParagraphStyle()
            style.alignment = alignment
            style.lineBreakMode = .byTruncatingTail
            (text as NSString).draw(in: rect, withAttributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold),
                .foregroundColor: color, .paragraphStyle: style
            ])
        }
        printText(String(tag), 15, CupInk.turf, NSRect(x: 9, y: 19, width: 26, height: 20), alignment: .center)
        let nameWidth: CGFloat = duplicate ? 155 : 214
        printText(runner.name, 14, CupInk.chalk, NSRect(x: 45, y: 8, width: nameWidth, height: 19))
        if duplicate {
            printText(String(runner.pid), 11, CupInk.chalk.withAlphaComponent(0.8),
                      NSRect(x: 202, y: 10, width: 55, height: 16), alignment: .right)
        }
        printText(reading, 14, winner ? CupInk.gold : CupInk.chalk,
                  NSRect(x: 261, y: 8, width: 70, height: 19), alignment: .right)
        CupInk.chalk.withAlphaComponent(0.28).setFill()
        NSRect(x: 46, y: 49, width: 283, height: 1).fill()
        for x in stride(from: 91, through: 314, by: 45) {
            NSRect(x: x, y: 46, width: 1, height: 4).fill()
        }
        (winner ? CupInk.gold : CupInk.chalk.withAlphaComponent(0.54)).setFill()
        for i in 0..<6 {
            NSRect(x: 327 + (i % 2) * 3, y: 32 + i * 3, width: 3, height: 3).fill()
        }
    }
}

/// Compact, right-facing racehorse. Keep the entire lane clickable.
private final class Jockey: NSView {
    override var isFlipped: Bool { true }
    var color = CupInk.gold
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        CupInk.chalk.setFill()
        CupInk.chalk.setStroke()
        NSBezierPath(ovalIn: NSRect(x: 6, y: 7, width: 15, height: 6)).fill()
        let line = NSBezierPath()
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        line.lineWidth = 1.7
        line.move(to: NSPoint(x: 9, y: 9))
        line.curve(to: NSPoint(x: 1, y: 8), controlPoint1: NSPoint(x: 5, y: 4), controlPoint2: NSPoint(x: 3, y: 10))
        for (start, knee, hoof) in [(10, 6, 2), (12, 10, 13), (17, 21, 19), (18, 22, 27)] {
            line.move(to: NSPoint(x: start, y: 11))
            line.line(to: NSPoint(x: knee, y: 14))
            line.line(to: NSPoint(x: hoof, y: 16))
        }
        line.stroke()
        let neck = NSBezierPath()
        neck.move(to: NSPoint(x: 16, y: 8))
        for point in [(23, 3), (24, 1), (25, 4), (29, 7), (27, 9), (23, 7), (20, 12)] {
            neck.line(to: NSPoint(x: point.0, y: point.1))
        }
        neck.fill()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 16, y: 0, width: 4, height: 4)).fill()
        let rider = NSBezierPath()
        rider.move(to: NSPoint(x: 10, y: 9))
        rider.line(to: NSPoint(x: 15, y: 4))
        rider.line(to: NSPoint(x: 19, y: 6))
        rider.line(to: NSPoint(x: 15, y: 9))
        rider.fill()
    }
}
