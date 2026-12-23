import AppKit
import AVFAudio

@MainActor
final class QuintetView: NSView {
    override var isFlipped: Bool { true }
    private let language: AppLanguage
    private let roll: MusicRoll
    private let tray = PanelStyle.group(in: .zero)
    private let rows = (0..<(ProcessLimits.choices.last ?? 10)).map { VoiceRow(index: $0) }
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
        addSubview(tray)
        for row in rows { addSubview(row) }
        status.frame = NSRect(x: 12, y: 316, width: 344, height: 20)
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
        // Keep the paper and the voices together until the last note decays.
        if player == nil { displayLatest() }
    }

    private func displayLatest() {
        let count = max(5, latest.notes.count)
        let height = CGFloat(228 - (count - 5) * 10)
        roll.frame = NSRect(x: 0, y: 0, width: 368, height: height)
        roll.score = latest
        tray.frame = NSRect(x: 0, y: height + 10, width: 368, height: 404 - height)
        let step = floor((tray.frame.height - 14) / CGFloat(count))
        let start = tray.frame.midY - step * CGFloat(latest.notes.count) / 2
        for (i, row) in rows.enumerated() {
            row.isHidden = i >= latest.notes.count
            if !row.isHidden {
                row.frame = NSRect(x: 10, y: (start + step * CGFloat(i)).rounded(), width: 348, height: step)
                row.show(latest.notes[i])
            }
        }
        status.isHidden = !latest.notes.isEmpty
        button.isEnabled = !latest.notes.isEmpty
        button.title = language.text("Play", "播放")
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
        let melody = latest.events.filter { $0.role == .melody }
        playback = Task { [weak self, weak sound] in
            var last: Int?
            while !Task.isCancelled, let sound, sound.isPlaying {
                let time = sound.currentTime
                let note = melody.last { $0.start <= time }
                let active = note?.noteIndex
                if last != active {
                    self?.highlight(active)
                    last = active
                }
                let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                self?.roll.playhead = reduce ? note?.start : time
                // The audio clock owns timing, even after a late wakeup. With
                // Reduce Motion only wake at the next melody strike or the end.
                let next = melody.first { $0.start > time }?.start ?? sound.duration
                let delay = reduce ? max(0.01, next - time) : 1.0 / 24
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
            if !Task.isCancelled { self?.stop() }
        }
    }

    private func highlight(_ active: Int?) {
        for (i, row) in rows.enumerated() { row.highlight(i == active) }
    }

    func stop() {
        playback?.cancel()
        playback = nil
        player?.stop()
        player = nil
        roll.playhead = nil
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
        rank = String(format: "%02d", index + 1)
        super.init(frame: .zero)
        identifier = .init("quintetVoice\(index)")
        number.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        number.textColor = .secondaryLabelColor
        pitch.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingMiddle
        value.alignment = .right
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        for field in [number, pitch, name, value] { addSubview(field) }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        wantsLayer = true
        layer?.cornerRadius = 7
        highlight(false)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let y = floor(bounds.midY - 9)
        number.frame = NSRect(x: 6, y: y + 1, width: 25, height: 16)
        pitch.frame = NSRect(x: 36, y: y, width: 34, height: 18)
        name.frame = NSRect(x: 71, y: y, width: 181, height: 18)
        value.frame = NSRect(x: 253, y: y, width: 90, height: 18)
    }

    func show(_ note: Quintet.Note) {
        pitch.stringValue = note.name
        name.stringValue = note.process.name
        value.stringValue = DashboardFormat.memory(note.process.value)
#if APP_STORE
        toolTip = note.process.name
#else
        toolTip = "\(note.process.name) · PID \(note.process.pid)"
#endif
        setAccessibilityLabel("\(name.stringValue), \(pitch.stringValue), \(value.stringValue)")
    }

    func highlight(_ active: Bool) {
        number.stringValue = active ? "▶" : rank
        pitch.textColor = active ? .controlAccentColor : .labelColor
        name.font = .systemFont(ofSize: 13, weight: active ? .bold : .regular)
        layer?.backgroundColor = active ? NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor : nil
    }
}
