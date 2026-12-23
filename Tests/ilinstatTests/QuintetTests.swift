import AppKit
import Testing
@testable import ilinstat

private func voice(_ name: String, _ mb: Double, pid: pid_t = 1) -> ProcessReading {
    ProcessReading(pid: pid, name: name, value: mb * 1_048_576)
}

@Test func quintetMapsNamesToStablePentatonicPitches() throws {
    let low = try #require(Quintet(ram: [voice("Xcode", 100)]).notes.first)
    let high = try #require(Quintet(ram: [voice("Xcode", 4096, pid: 999)]).notes.first)
    #expect(low.name == "G4")
    #expect(abs(low.frequency - 392) < 0.1)
    #expect(low.pitch == high.pitch)
    #expect(low.sustain < high.sustain)
    let concertA = try #require(Quintet(ram: [voice("Safari", 500)]).notes.first)
    #expect(concertA.frequency == 440)
    #expect(Quintet.scale.allSatisfy { [0, 2, 4, 7, 9].contains($0.midi % 12) })
    let names = Quintet(ram: [voice("É", 10), voice("E\u{301}", 20)])
    #expect(names.notes[0].pitch == names.notes[1].pitch)
}

@Test func quintetUsesOnlyTheAvailableRAMRanking() {
    let readings = (1...12).map { voice("Helper", Double($0 * 100), pid: pid_t($0)) }
    let score = Quintet(ram: readings)
    #expect(score.notes.map { $0.process.pid } == [12, 11, 10, 9, 8, 7, 6, 5, 4, 3])
    let sparse = Quintet(ram: [voice("A", 0), voice("B", .infinity), voice("C", 100), voice("D", .nan)])
    #expect(sparse.notes.map { $0.process.name } == ["C"])
    #expect(sparse.events.allSatisfy { $0.noteIndex == 0 })
    let empty = Quintet(ram: [])
    #expect(empty.events.isEmpty && empty.duration == 0 && empty.pcm().isEmpty)
}

@Test(arguments: 5...10)
func quintetPlaysEachRankInBothPhrases(count: Int) throws {
    let readings = (1...count).map { voice("App \($0)", Double($0 * 100), pid: pid_t($0)) }
    let score = Quintet(ram: readings)
    #expect(score.notes.count == count)
    #expect(score.events == Quintet(ram: readings.reversed()).events)
    #expect(score.events.map(\.start) == score.events.map(\.start).sorted())
    #expect(score.events.allSatisfy {
        score.notes.indices.contains($0.noteIndex) && $0.start >= 0 &&
        $0.duration > 0 && $0.start + $0.duration <= score.duration
    })
    let melody = score.events.filter { $0.role == .melody }
    let ranks = Array(0..<count)
    try #require(melody.map(\.noteIndex) == ranks + ranks.reversed())
    #expect(melody.allSatisfy {
        $0.midi == Quintet.scale[score.notes[$0.noteIndex].pitch].midi &&
        $0.duration >= score.notes[$0.noteIndex].sustain
    })
    #expect(melody[count].start - melody[count - 1].start > Quintet.interval * 1.5)
    #expect(score.events.contains { $0.role == .bass && $0.midi < 55 })
    let downbeats = Set(melody.map(\.start))
    #expect(score.events.contains { $0.role == .harmony && !downbeats.contains($0.start) })
    #expect((5...10).contains(score.duration))
    #expect(score.duration - melody[2 * count - 1].start > 1.5)
}

@Test func quintetRendersTheBassAndOffbeatAlongsideTheMelody() {
    let score = Quintet(ram: (1...5).map { voice("Safari", 512, pid: pid_t($0)) })
    let pcm = score.pcm()
    // Measure a single frequency in a 150 ms window, independent of phase.
    func amplitude(_ hz: Double, at start: Double) -> Double {
        let rate = Double(Quintet.sampleRate)
        let window = pcm.dropFirst(Int(start * rate)).prefix(Int(0.15 * rate))
        var x = 0.0, y = 0.0
        for (i, frame) in window.enumerated() {
            let phase = 2 * Double.pi * hz * Double(i) / rate
            x += Double(frame) * cos(phase)
            y += Double(frame) * sin(phase)
        }
        return 2 * hypot(x, y) / Double(window.count)
    }
    #expect(amplitude(440, at: 0) > 2_000)       // Safari's A4
    #expect(amplitude(130.81, at: 0) > 1_000)    // C3 bass
    #expect(amplitude(196, at: 0) < 300)         // G3 waits for the offbeat
    #expect(amplitude(196, at: 0.21) > 1_000)
}

@Test func quintetSynthesizesShortBoundedPCMAndWAV() {
    // Repeated long notes at the same pitch stress overlap and headroom.
    let score = Quintet(ram: (1...10).map { voice("Safari", 65_536, pid: pid_t($0)) })
    let pcm = score.pcm()
    let length = Double(pcm.count) / Double(Quintet.sampleRate)
    #expect(abs(length - score.duration) < 1 / Double(Quintet.sampleRate))
    #expect((9...10).contains(length))
    #expect(pcm.first == 0 && pcm.last == 0)
    let tail = pcm.suffix(Quintet.sampleRate / 4).map { abs(Int($0)) }.max() ?? 0
    #expect((1...1_000).contains(tail))
    let peak = pcm.map { abs(Int($0)) }.max() ?? 0
    #expect((2_000...16_000).contains(peak))
    let wav = score.wav()
    #expect(wav.count == 44 + 2 * pcm.count)
    #expect(String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
    #expect(String(decoding: wav[8..<16], as: UTF8.self) == "WAVEfmt ")
    #expect(String(decoding: wav[36..<40], as: UTF8.self) == "data")
    let rate = wav.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 24, as: UInt32.self) }
    #expect(Int(rate) == Quintet.sampleRate)
    let payload = pcm.withUnsafeBytes { Data($0) }
    #expect(wav.dropFirst(44) == payload)
}

@MainActor
@Test func quintetControlsDoNotAutoplayOrShowInventedRows() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        let view = QuintetView(language: language)
        let button = try #require(view.subviews.first { $0.identifier?.rawValue == "quintetPlay" } as? NSButton)
        let rows = view.subviews.filter { $0.identifier?.rawValue.hasPrefix("quintetVoice") == true }
        #expect(!button.isEnabled)
        view.update(ram: [voice("Safari", 512), voice("Xcode", 1024, pid: 3)])
        #expect(rows.filter { !$0.isHidden }.count == 2)
        #expect(rows.first?.accessibilityLabel()?.contains("Xcode") == true)
        #expect(button.isEnabled && button.title == language.text("Play", "播放"))
        view.stop()
        view.update(ram: [])
        #expect(rows.allSatisfy { $0.isHidden })
        #expect(!button.isEnabled)
    }
}
