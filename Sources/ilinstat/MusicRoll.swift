import AppKit

/// The roll spans two phrases. Each slot and each plucked tine is driven by
/// the same event as its sound, including the low and inner voices.
final class MusicRoll: NSView {
    override var isFlipped: Bool { true }
    var score = Quintet(ram: []) { didSet { needsDisplay = true } }
    var playhead: Double? { didSet { needsDisplay = true } }
    private let heading: String
    private let ink = NSColor(srgbRed: 0.09, green: 0.15, blue: 0.22, alpha: 1)
    private let gold = NSColor(srgbRed: 1.0, green: 0.84, blue: 0.53, alpha: 1)
    private let copper = NSColor(srgbRed: 0.79, green: 0.32, blue: 0.16, alpha: 1)
    private let jade = NSColor(srgbRed: 0.08, green: 0.49, blue: 0.46, alpha: 1)

    init(language: AppLanguage) {
        heading = language.text("Memory Music Box", "記憶體八音盒", "内存八音盒")
        super.init(frame: .zero)
        identifier = .init("quintetRoll")
#if APP_STORE
        toolTip = language.text("Up to 10 recent RAM readings. Higher usage plays a higher note.",
                                "最近 10 筆 RAM 讀數，用量越高，音越高。",
                                "最近 10 次 RAM 读数，用量越高，音越高。")
#else
        toolTip = language.text("Names set the pitch. More RAM lets a note ring longer.",
                                "程序名稱決定音高，佔用記憶體越多，延音越長。",
                                "进程名称决定音高，占用内存越多，延音越长。")
#endif
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(heading)
        setAccessibilityHelp(toolTip)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).addClip()
        NSGradient(starting: ink.blended(withFraction: 0.12, of: .white)!, ending: ink)?.draw(in: bounds, angle: 90)
        gold.withAlphaComponent(0.52).setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 5), xRadius: 14, yRadius: 14).stroke()
        let type = NSFont(name: "Georgia-Bold", size: 20) ?? .systemFont(ofSize: 20, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: type, .foregroundColor: gold]
        let size = (heading as NSString).size(withAttributes: attrs)
        (heading as NSString).draw(at: NSPoint(x: bounds.midX - size.width / 2, y: 25 - size.height / 2), withAttributes: attrs)
        for side: CGFloat in [-1, 1] {
            let inner = bounds.midX + side * (size.width / 2 + 13)
            let outer = bounds.midX + side * 153
            gold.withAlphaComponent(0.65).setFill()
            NSRect(x: min(inner, outer), y: 24, width: abs(inner - outer), height: 1).fill()
            gold.setFill()
            NSBezierPath(ovalIn: NSRect(x: inner - 2.5, y: 22, width: 5, height: 5)).fill()
        }

        let paper = NSRect(x: 0, y: 46, width: bounds.width, height: bounds.height - 94)
        let edge = NSColor(srgbRed: 0.86, green: 0.74, blue: 0.55, alpha: 1)
        let cream = NSColor(srgbRed: 1, green: 0.97, blue: 0.85, alpha: 1)
        NSGradient(colors: [edge, cream, cream, cream, cream, edge])?.draw(in: paper, angle: 90)
        ink.setFill()
        for x in stride(from: 7, to: 368, by: 12) {
            for y in [paper.minY + 5, paper.maxY - 9] {
                NSBezierPath(roundedRect: NSRect(x: CGFloat(x), y: y, width: 6, height: 4), xRadius: 1, yRadius: 1).fill()
            }
        }
        let music = paper.insetBy(dx: 19, dy: 17)
        let beat = music.width / Double(max(1, score.notes.count * 2 + 1))
        ink.withAlphaComponent(0.12).setFill()
        for lane in 0...10 {
            NSRect(x: 0, y: music.minY + CGFloat(lane) * music.height / 10, width: paper.width, height: 0.7).fill()
        }
        NSRect(x: music.midX - 0.5, y: music.minY, width: 1, height: music.height).fill()
        func x(_ time: Double) -> Double { music.minX + beat * (0.5 + time / Quintet.interval) }
        if let playhead, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let needle = min(x(playhead), music.maxX + 5)
            copper.withAlphaComponent(0.14).setFill()
            NSRect(x: needle - 5, y: paper.minY, width: 10, height: paper.height).fill()
            copper.setFill()
            NSRect(x: needle - 0.75, y: paper.minY, width: 1.5, height: paper.height).fill()
        }
        for event in score.events {
            let lane = switch event.role {
            case .bass: 0.10 * Double(event.midi - 41) / 7
            case .harmony: 0.23 + 0.18 * Double(event.midi - 50) / 14
            case .melody: 0.56 + 0.44 * Double(event.midi - 67) / 21
            }
            let y = music.maxY - music.height * lane
            let main = event.role == .melody
            let width = min(beat * 0.84, (main ? 15 : 9) * event.duration)
            let h: CGFloat = main ? 7 : 4.5
            let slot = NSRect(x: x(event.start) - width / 2, y: y - h / 2, width: width, height: h)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: slot.offsetBy(dx: 0, dy: 1.5), xRadius: h / 2, yRadius: h / 2).fill()
            let color = main ? ink : (event.role == .bass ? copper : jade)
            (isRinging(event) ? .systemRed : color).setFill()
            NSBezierPath(roundedRect: slot, xRadius: h / 2, yRadius: h / 2).fill()
        }
        drawComb(y: paper.maxY)
    }

    private func isRinging(_ event: Quintet.Event) -> Bool {
        guard let playhead else { return false }
        return playhead >= event.start && playhead < event.start + min(Quintet.interval, event.duration)
    }

    private func drawComb(y: CGFloat) {
        let ringing = Set(score.events.filter { isRinging($0) }.map(\.midi))
        let brass = NSGradient(colors: [gold.shadow(withLevel: 0.48)!, gold, gold.shadow(withLevel: 0.22)!])
        for index in 0..<48 {
            let active = ringing.contains(41 + index)
            let h = 29 - CGFloat(index) * 0.29
            let tine = NSRect(x: 41 + CGFloat(index) * 6, y: y + 34 - h, width: 4, height: h)
            let path = NSBezierPath(roundedRect: tine, xRadius: 1.6, yRadius: 1.6)
            if active {
                NSColor.white.setFill()
                path.fill()
            } else {
                brass?.draw(in: path, angle: 0)
            }
        }
        brass?.draw(in: NSRect(x: 34, y: y + 30, width: 300, height: 6), angle: 90)
        for x: CGFloat in [21, 347] {
            let screw = NSBezierPath(ovalIn: NSRect(x: x - 5, y: y + 18, width: 10, height: 10))
            brass?.draw(in: screw, angle: 45)
            ink.setFill()
            NSRect(x: x - 3, y: y + 22, width: 6, height: 1.5).fill()
        }
    }
}
