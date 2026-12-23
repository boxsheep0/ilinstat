import AppKit
import Testing
@testable import ilinstat

private func field(_ pids: [pid_t]) -> [ProcessReading] {
    pids.enumerated().map { index, pid in
        ProcessReading(pid: pid, name: "Helper", value: 10 / Double(index + 1))
    }
}

@Test func cupUsesNextNewSampleAndFreezesTheFinish() {
    var game = CPUCup()
    game.update(nil)
    #expect(game.warmingUp)
    game.update(field([1, 2, 3, 4, 5, 6]))
    #expect(game.runners.map(\.pid) == [1, 2, 3, 4, 5])
    game.choose(6)
    #expect(game.pick == nil)
    game.sampleWillBegin()
    game.choose(2)
    game.choose(1)
    #expect(game.pick == 2)
    // This sample was already being measured at the time of the pick.
    game.update(field([1, 2]))
    #expect(game.result == nil)
    #expect(game.runners.count == 5)
    game.sampleWillBegin()
    game.update(field([2, 1]))
    #expect(game.result == .win)
    #expect(game.winner?.pid == 2)
    #expect(game.score == .init(streak: 1, best: 1))
    game.update(field([3, 4, 5]))
    #expect(game.finish.map(\.pid) == [2, 1])
    #expect(game.score.streak == 1)
    game.replay()
    #expect(game.runners.map(\.pid) == [3, 4, 5])
    #expect(game.pick == nil && game.result == nil && game.winner == nil)
}

@Test func cupDistinguishesDuplicateNamesOutsidersAndMissingData() {
    var game = CPUCup(score: .init(streak: 3, best: 5))
    game.update(field([11, 22]))
    game.choose(11)
    game.update(nil)
    #expect(game.result == nil)
    game.update([])
    #expect(game.result == .void)
    #expect(game.score == .init(streak: 3, best: 5))
    game.replay()
    #expect(game.runners.isEmpty)
    game.update(field([11, 22]))
    game.choose(11)
    game.update(field([22, 11]))
    #expect(game.result == .loss)
    #expect(game.score == .init(streak: 0, best: 5))
    game.replay()
    game.choose(11)
    game.update(field([33, 22, 11]))
    #expect(game.result == .upset)
    #expect(game.winner?.pid == 33)
    #expect(game.score.best == 5)
}

@MainActor
@Test func cupControlsKeepOnlyCompletedStreaks() throws {
    _ = NSApplication.shared
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let view = CupView(language: .traditional, interval: 60, defaults: defaults)
    func button(_ id: String) throws -> NSButton {
        try #require(view.subviews.first { $0.identifier?.rawValue == id } as? NSButton)
    }
    let second = try button("cupLane2")
    let replay = try button("cupReplay")
    let status = try #require(view.subviews.first { $0.identifier?.rawValue == "cupStatus" } as? NSTextField)
    #expect(second.isHidden && replay.isHidden)
    view.update(cpu: field([1, 2]))
    #expect(second.isEnabled && !second.isHidden)
    #expect(second.toolTip?.contains("PID 2") == true)
    _ = second.sendAction(second.action, to: second.target)
    #expect(!second.isEnabled)
    view.stop()
    #expect(defaults.persistentDomain(forName: name)?.isEmpty != false)
    view.update(cpu: field([1, 2]))
    _ = second.sendAction(second.action, to: second.target)
    view.sampleWillBegin()
    view.update(cpu: field([2, 1]))
    #expect(!replay.isHidden && status.stringValue.contains("#2"))
    #expect(CPUCup.Score(defaults: defaults) == .init(streak: 1, best: 1))
    _ = replay.sendAction(replay.action, to: replay.target)
    #expect(second.isEnabled && replay.isHidden)
    _ = second.sendAction(second.action, to: second.target)
    view.update(cpu: field([3]))
    #expect(status.stringValue.contains("爆冷"))
    #expect(CPUCup.Score(defaults: defaults) == .init(streak: 0, best: 1))
    let saved = defaults.persistentDomain(forName: name) ?? [:]
    #expect(Set(saved.keys) == ["cupBest", "cupStreak"])
    #expect(saved.values.allSatisfy { $0 is Int })
    view.stop()
}
