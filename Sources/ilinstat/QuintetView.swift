import AppKit
import AVFAudio

@MainActor
final class QuintetView: NSView {
    override var isFlipped: Bool { true }
    private let language: AppLanguage
    private let roll: MusicRoll
    private let rows = (0..<5).map { VoiceRow(index: $0) }
    private let status = NSTextField(labelWithString: "")
    private let button = NSButton(title: "", target: nil, action: nil)
    private var latest = Quintet(ram: [])
    private var player: AVAudioPlayer?
    private var playback: Task<Void, Never>?

    init(language: AppLanguage) {
        self.language = language
        roll = MusicRoll(language: language)
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 474))
        addSubview(roll)
        addSubview(PanelStyle.group(in: NSRect(x: 0, y: 222, width: 368, height: 192)))
        for row in rows { addSubview(row) }
        status.frame = NSRect(x: 12, y: 308, width: 344, height: 20)
        status.textColor = .secondaryLabelColor
        status.alignment = .center
        status.stringValue = language.sampling
        addSubview(status)
        button.identifier = .init("quintetPlay")
        button.target = self
        button.action = #selector(toggle)
        button.usePanelStyle()
        button.frame = NSRect(x: 90, y: 426, width: 188, height: 40)
        button.imagePosition = .imageLeading
        button.symbolConfiguration = .init(pointSize: 12, weight: .medium)
        addSubview(button)
        displayLatest()
    }

    required init?(coder: NSCoder) { nil }

    func update(ram: [ProcessReading]) {
        latest = Quintet(ram: ram)
        status.stringValue = language.noProcesses
        // During a performance the roll and rows belong to the same frozen WAV.
        if player == nil { displayLatest() }
    }

    private func displayLatest() {
        roll.notes = latest.notes
        for (i, row) in rows.enumerated() {
            row.isHidden = i >= latest.notes.count
            if !row.isHidden { row.show(latest.notes[i]) }
        }
        status.isHidden = !latest.notes.isEmpty
        button.isEnabled = !latest.notes.isEmpty
        button.title = language.text("Play", "播放", "播放")
        button.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: nil)
    }

    @objc private func toggle() {
        if player != nil { stop(); return }
        guard !latest.notes.isEmpty else { return }
        guard let sound = try? AVAudioPlayer(data: latest.wav()), sound.play() else {
            button.title = language.text("Retry playback", "重新播放", "重试播放")
            return
        }
        player = sound
        button.title = language.text("Stop", "停止")
        button.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)
        let count = latest.notes.count
        highlight(0)
        // Wake only at note boundaries and at the end. Anchor each wait to the
        // audio clock so a delayed wakeup doesn't shift the rest of the score.
        playback = Task { [weak self, weak sound] in
            for i in 1...count {
                guard let sound, !Task.isCancelled else { return }
                let end = i == count ? sound.duration : Double(i) * Quintet.interval
                let delay = max(0, end - sound.currentTime)
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                guard !Task.isCancelled else { return }
                if i == count || !sound.isPlaying { self?.stop(); return }
                self?.highlight(i)
            }
        }
    }

    private func highlight(_ active: Int?) {
        roll.active = active
        for (i, row) in rows.enumerated() { row.highlight(i == active) }
    }

    func stop() {
        playback?.cancel()
        playback = nil
        player?.stop()
        player = nil
        highlight(nil)
        displayLatest()
    }
}

private final class VoiceRow: NSView {
    private let number = NSTextField(labelWithString: "")
    private let pitch = NSTextField(labelWithString: "")
    private let name = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")
    private let rank: String

    init(index: Int) {
        rank = "0\(index + 1)"
        super.init(frame: NSRect(x: 12, y: 233 + 34 * index, width: 344, height: 34))
        identifier = .init("quintetVoice\(index)")
        number.frame = NSRect(x: 4, y: 9, width: 25, height: 16)
        pitch.frame = NSRect(x: 34, y: 8, width: 34, height: 18)
        name.frame = NSRect(x: 69, y: 8, width: 181, height: 18)
        value.frame = NSRect(x: 251, y: 8, width: 90, height: 18)
        number.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        number.textColor = .secondaryLabelColor
        pitch.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingMiddle
        value.alignment = .right
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        for field in [number, pitch, name, value] { addSubview(field) }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        highlight(false)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ note: Quintet.Note) {
        pitch.stringValue = note.name
        name.stringValue = note.process.name
        value.stringValue = DashboardFormat.memory(note.process.value)
        toolTip = "\(note.process.name) · PID \(note.process.pid)"
        setAccessibilityLabel("\(name.stringValue), \(pitch.stringValue), \(value.stringValue)")
    }

    func highlight(_ active: Bool) {
        number.stringValue = active ? "▶" : rank
        pitch.textColor = active ? .controlAccentColor : .labelColor
        name.font = .systemFont(ofSize: 13, weight: active ? .bold : .regular)
    }
}

/// A perforated music-box roll. Pitch selects the lane, sustain sets the slot length.
private final class MusicRoll: NSView {
    override var isFlipped: Bool { true }
    var notes: [Quintet.Note] = [] { didSet { needsDisplay = true } }
    var active: Int? { didSet { needsDisplay = true } }
    private let heading: String
    private let ink = NSColor(srgbRed: 0.17, green: 0.20, blue: 0.26, alpha: 1)
    private let brass = NSColor(srgbRed: 0.94, green: 0.78, blue: 0.48, alpha: 1)
    private let accent = NSColor(srgbRed: 0.78, green: 0.26, blue: 0.10, alpha: 1)

    init(language: AppLanguage) {
        heading = language.text("Memory Quintet", "記憶體五重奏", "内存五重奏")
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 212))
        identifier = .init("quintetRoll")
        toolTip = language.text("Process names set pitch. More RAM means longer notes.",
                                "程序名稱決定音高，佔用記憶體越多，延音越長。",
                                "进程名称决定音高，占用内存越多，延音越长。")
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(heading)
        setAccessibilityHelp(toolTip)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).addClip()
        ink.setFill()
        bounds.fill()
        let type = NSFont(name: "Georgia-Bold", size: 21) ?? .systemFont(ofSize: 21, weight: .semibold)
        center(heading, x: 184, y: 26, font: type, color: brass)
        brass.withAlphaComponent(0.56).setFill()
        for x in [27, 289] { NSRect(x: x, y: 26, width: 52, height: 1).fill() }

        let paper = NSRect(x: 0, y: 51, width: 368, height: 126)
        NSColor(srgbRed: 1, green: 0.964, blue: 0.853, alpha: 1).setFill()
        paper.fill()
        ink.setFill()
        for x in stride(from: 4, to: 368, by: 12) {
            for y in [56, 167] {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 5, height: 5), xRadius: 1, yRadius: 1).fill()
            }
        }
        ink.withAlphaComponent(0.14).setFill()
        for lane in Quintet.scale.indices {
            NSRect(x: 0, y: 69 + 10 * lane, width: 368, height: 1).fill()
        }
        for (i, note) in notes.enumerated() {
            let x = 48 + CGFloat(i) * 68
            let y = CGFloat(159 - note.pitch * 10)
            let length = CGFloat(note.sustain * 53)
            let selected = active == i
            if selected && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                accent.withAlphaComponent(0.12).setFill()
                NSRect(x: x - 30, y: 51, width: 60, height: 126).fill()
            }
            let slot = NSRect(x: x - length / 2, y: y - 4, width: length, height: 9)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: slot.offsetBy(dx: 0, dy: 1.5), xRadius: 4.5, yRadius: 4.5).fill()
            (selected ? accent : ink).setFill()
            NSBezierPath(roundedRect: slot, xRadius: 4.5, yRadius: 4.5).fill()
            center(note.name, x: x, y: 194, font: .monospacedSystemFont(ofSize: 13, weight: .semibold),
                   color: selected ? .white : brass)
        }
    }

    private func center(_ string: String, x: CGFloat, y: CGFloat, font: NSFont, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (string as NSString).size(withAttributes: attrs)
        (string as NSString).draw(at: NSPoint(x: x - size.width / 2, y: y - size.height / 2), withAttributes: attrs)
    }
}
