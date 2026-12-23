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

@Test func quintetUsesOnlyTheAvailableTopFive() {
    let readings = (1...7).map { voice("Helper", Double($0 * 100), pid: pid_t($0)) }
    let score = Quintet(ram: readings)
    #expect(score.notes.map { $0.process.pid } == [7, 6, 5, 4, 3])
    let sparse = Quintet(ram: [voice("A", 0), voice("B", .infinity), voice("C", 100)])
    #expect(sparse.notes.map { $0.process.name } == ["C"])
    #expect(Quintet(ram: []).pcm().isEmpty)
}

@Test func quintetSynthesizesShortBoundedPCMAndWAV() {
    // Repeated long notes at the same pitch stress overlap and headroom.
    let score = Quintet(ram: (1...5).map { voice("Safari", 65_536, pid: pid_t($0)) })
    let pcm = score.pcm()
    let length = Double(pcm.count) / Double(Quintet.sampleRate)
    #expect((1.6...2.1).contains(length))
    #expect(pcm.first == 0 && pcm.last == 0)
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
