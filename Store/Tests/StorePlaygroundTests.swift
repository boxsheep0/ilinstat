import AppKit
import XCTest
@testable import ilinstat

final class StorePlaygroundTests: XCTestCase {
    private func memory(_ kilobytes: UInt64) -> MemoryUsage {
        MemoryUsage(app: kilobytes * 1024, wired: 0, compressed: 0, total: 64 * 1024 * 1024)
    }

    func testReceiptUsesWholeMachineAndNoInventedSamples() {
        var history = StoreHistory()
        XCTAssertNil(StorePlayground.receipt(history).cpu)
        XCTAssertTrue(StorePlayground.receipt(history).ram.isEmpty)
        XCTAssertNil(StorePlayground.race(history))
        XCTAssertTrue(StorePlayground.music(history, language: .traditional).isEmpty)

        history.append(cpu: CPUUsage(user: 3, system: 2, idle: 5), ram: memory(16_384))
        history.append(ram: memory(32_768))
        let ticket = StorePlayground.receipt(history)
        XCTAssertEqual(ticket.cpu?.first?.name, "CPU")
        XCTAssertEqual(ticket.cpu?.first?.value, 50)
        XCTAssertEqual(ticket.ram.first?.name, "RAM · 50%")
        XCTAssertEqual(ticket.ram.first?.value, 32 * 1_048_576)
    }

    func testEveryMenuPercentageHasExactlyOneLane() throws {
        var history = StoreHistory()
        for percent in 0...100 {
            history.append(cpu: CPUUsage(user: UInt64(percent), system: 0, idle: UInt64(100 - percent)))
            let lanes = try XCTUnwrap(StorePlayground.race(history))
            XCTAssertEqual(lanes.count, 5)
            let matches = lanes.filter(StorePlayground.matches)
            XCTAssertEqual(matches.count, 1)
            XCTAssertEqual(matches.first?.value, Double(percent))
        }
    }

    func testNextWholeMachineSampleSettlesTheCupExactlyOnce() {
        var history = StoreHistory()
        var cup = CPUCup()
        let idle = CPUUsage(user: 0, system: 0, idle: 100)
        let busy = CPUUsage(user: 75, system: 25, idle: 0)
        history.append(cpu: idle)
        cup.update(StorePlayground.race(history))
        cup.choose(0)
        history.append(cpu: idle)
        cup.update(StorePlayground.race(history))
        XCTAssertEqual(cup.result, .win)
        XCTAssertEqual(cup.winner?.value, 0)
        history.append(cpu: busy)
        cup.update(StorePlayground.race(history))
        XCTAssertEqual(cup.score.streak, 1)
        XCTAssertEqual(cup.winner?.value, 0)
        cup.replay()
        cup.choose(1)
        history.append(cpu: busy)
        cup.update(StorePlayground.race(history))
        XCTAssertEqual(cup.result, .loss)
        XCTAssertEqual(cup.winner?.value, 100)
        XCTAssertEqual(cup.score.streak, 0)
        XCTAssertEqual(cup.score.best, 1)
    }

    func testMusicUsesRealDeltasAndTheTenMostRecentSamplesInTimeOrder() {
        var history = StoreHistory()
        for _ in 0..<StoreHistory.capacity { history.append(ram: memory(2048)) }
        for kb in [4096, 4100, 4092, 4092, 4096, 4098, 4092, 4096, 4098, 4100] {
            history.append(ram: memory(UInt64(kb)))
        }
        let readings = StorePlayground.music(history, language: .traditional)
        XCTAssertEqual(readings.count, 10)
        XCTAssertEqual(readings.prefix(4).map(\.name), ["起點", "+4 KB", "−8 KB", "±0 KB"])
        let score = Quintet(ram: readings)
        XCTAssertEqual(score.notes.map(\.process.value), history.ram.suffix(10).map { Double($0.used) })
        guard score.notes.count == 10 else { return XCTFail("Expected the ten latest RAM samples") }
        XCTAssertEqual(score.notes[1].pitch, Quintet.scale.count - 1)
        XCTAssertEqual(score.notes[2].pitch, 0)
        XCTAssertEqual(score.notes[2].pitch, score.notes[3].pitch)
        XCTAssertLessThan(score.notes[2].sustain, score.notes[1].sustain)
    }

    func testStableRAMProducesOnePitchRegardlessOfLanguage() {
        var history = StoreHistory()
        for _ in 0..<5 { history.append(ram: memory(4096)) }
        let english = Quintet(ram: StorePlayground.music(history, language: .english))
        let chinese = Quintet(ram: StorePlayground.music(history, language: .simplified))
        XCTAssertEqual(english.events, chinese.events)
        XCTAssertEqual(Set(english.notes.map(\.pitch)).count, 1)
    }

    @MainActor
    func testRAMRefreshDoesNotFinishACPUGuessAndUpdatesMusic() throws {
        _ = NSApplication.shared
        var history = StoreHistory()
        history.append(cpu: CPUUsage(user: 2, system: 1, idle: 7))
        let view = PlaygroundView(frame: NSRect(x: 0, y: 0, width: 392, height: 546),
                                  language: .traditional, interval: 2, thermal: .nominal, history: history) {}
        defer { view.stop() }
        let tabs = try XCTUnwrap(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        tabs.selectedSegment = 2
        _ = tabs.sendAction(tabs.action, to: tabs.target)
        let empty = try XCTUnwrap(view.subviews.compactMap { $0 as? QuintetView }.first)
        let placeholder = try XCTUnwrap(empty.subviews.compactMap { $0 as? NSTextField }.first)
        XCTAssertEqual(placeholder.stringValue, AppLanguage.traditional.sampling)
        history.append(ram: memory(4096))
        view.update(history: history)
        XCTAssertTrue(placeholder.isHidden)

        tabs.selectedSegment = 1
        _ = tabs.sendAction(tabs.action, to: tabs.target)
        let cup = try XCTUnwrap(view.subviews.compactMap { $0 as? CupView }.first)
        let buttons = cup.subviews.compactMap { $0 as? NSButton }
        let lane = try XCTUnwrap(buttons.first { $0.identifier?.rawValue == "cupLane4" })
        let replay = try XCTUnwrap(buttons.first { $0.identifier?.rawValue == "cupReplay" })
        XCTAssertTrue(lane.toolTip?.contains("30%") == true)
        XCTAssertFalse(lane.toolTip?.contains("PID") == true)
        _ = lane.sendAction(lane.action, to: lane.target)
        history.append(ram: memory(4100))
        view.update(history: history)
        XCTAssertFalse(lane.isEnabled)
        XCTAssertTrue(replay.isHidden)

        tabs.selectedSegment = 2
        _ = tabs.sendAction(tabs.action, to: tabs.target)
        let box = try XCTUnwrap(view.subviews.compactMap { $0 as? QuintetView }.first)
        let rows = box.subviews.filter { $0.identifier?.rawValue.hasPrefix("quintetVoice") == true }
        XCTAssertEqual(rows.filter { !$0.isHidden }.count, 2)
        let second = try XCTUnwrap(rows.first { $0.identifier?.rawValue == "quintetVoice1" })
        XCTAssertTrue(second.accessibilityLabel()?.contains("+4 KB") == true)
        XCTAssertFalse(second.toolTip?.contains("PID") == true)
    }
}
