import AppKit
import AVFAudio
import Testing
@testable import ilinstat

@MainActor
@Test func musicBoxMatchesEveryListSizeAndFitsThePlayground() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        let box = QuintetView(language: language)
        let roll = try #require(box.subviews.compactMap { $0 as? MusicRoll }.first)
        let rows = box.subviews.filter { $0.identifier?.rawValue.hasPrefix("quintetVoice") == true }
        let button = try #require(box.subviews.compactMap { $0 as? NSButton }.first)
        for count in ProcessLimits.choices.reversed() {
            let input = (1...count).map { ProcessReading(pid: pid_t($0), name: "Voice \($0)", value: Double($0 * 1_048_576)) }
            box.update(ram: input)
            box.layoutSubtreeIfNeeded()
            let visible = rows.filter { !$0.isHidden }
            #expect(visible.count == count)
            #expect(roll.score.notes.map(\.process.pid) == input.reversed().map(\.pid))
            #expect(roll.playhead == nil)
            #expect(box.subviews.allSatisfy { $0.isHidden || box.bounds.contains($0.frame) })
            var y = roll.frame.maxY
            for (index, row) in visible.enumerated() {
                #expect(y <= row.frame.minY)
                #expect(row.subviews.allSatisfy { row.bounds.contains($0.frame) })
                let fields = row.subviews.compactMap { $0 as? NSTextField }
                #expect(fields.first?.stringValue == String(format: "%02d", index + 1))
                y = row.frame.maxY
            }
            #expect(y < button.frame.minY)
        }
    }
}

@Test func musicBoxCanDecodeItsLongestPerformance() throws {
    let score = Quintet(ram: (1...10).map { ProcessReading(pid: pid_t($0), name: "Note \($0)", value: 4e9) })
    let player = try AVAudioPlayer(data: score.wav())
    #expect(!player.isPlaying)
    #expect(abs(player.duration - score.duration) < 0.001)
}
