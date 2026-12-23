import AppKit
import XCTest
@testable import ilinstat

final class HistoryTests: XCTestCase {
    func testIndependentWindowsAndNoSyntheticSamples() {
        var history = StoreHistory()
        history.append()
        history.append(cpu: CPUUsage(user: 0, system: 0, idle: 0),
                       ram: MemoryUsage(app: 0, wired: 0, compressed: 0, total: 0))
        XCTAssertEqual(history.cpuCount, 0)
        XCTAssertEqual(history.ramCount, 0)
        let initial = MemoryUsage(app: 4, wired: 1, compressed: 1, total: 10)
        history.append(ram: initial)
        let snapshot = history
        for user in UInt64(1)...80 {
            history.append(cpu: CPUUsage(user: user, system: 0, idle: 100 - user))
        }
        XCTAssertEqual(history.cpuCount, 80)
        XCTAssertEqual(history.cpu.map(\.user), Array(UInt64(21)...80))
        XCTAssertEqual(history.ram, [initial])
        XCTAssertTrue(snapshot.cpu.isEmpty)
        for app in UInt64(1)...65 {
            history.append(ram: MemoryUsage(app: app, wired: 0, compressed: 0, total: 100))
        }
        XCTAssertEqual(history.ramCount, 66)
        XCTAssertEqual(history.ram.map(\.app), Array(UInt64(6)...65))
        XCTAssertEqual(history.cpuCount, 80)
        XCTAssertEqual(snapshot.ram, [initial])
        history.append(cpu: history.cpu.last, ram: history.ram.last)
        XCTAssertEqual(history.cpuCount, 81)
        XCTAssertEqual(history.ramCount, 67)
        XCTAssertEqual(history.cpu.count, 60)
        XCTAssertEqual(history.ram.count, 60)
    }

    @MainActor
    func testChartsAndPlaygroundShareTheLatestReadings() throws {
        _ = NSApplication.shared
        for language in [AppLanguage.english, .traditional, .simplified] {
            let view = DashboardView(options: NSMenu(), language: language, thermal: .nominal,
                                     processLimits: ProcessLimits(cpu: 10, ram: 10)) {}
            XCTAssertEqual(view.bounds.size, NSSize(width: 392, height: 546))
            let charts = view.subviews.flatMap(\.subviews).compactMap { $0 as? HistoryChart }
            XCTAssertEqual(charts.count, 2)
            let cpu = try XCTUnwrap(charts.first { $0.identifier?.rawValue == "CPUHistory" })
            let ram = try XCTUnwrap(charts.first { $0.identifier?.rawValue == "RAMHistory" })
            for chart in charts {
                XCTAssertEqual(chart.accessibilityValue() as? String, language.sampling)
                XCTAssertTrue(chart.superview?.bounds.contains(chart.frame) == true)
            }
            var history = StoreHistory()
            history.append(cpu: CPUUsage(user: 7, system: 1, idle: 2),
                           ram: MemoryUsage(app: 2, wired: 1, compressed: 0, total: 10))
            view.update(history: history)
            view.update(history: history)
            let firstRAM = ram.accessibilityValue() as? String
            XCTAssertTrue(firstRAM?.contains("30.0%") == true)
            let buttons = view.subviews.compactMap { $0 as? NSButton }
            XCTAssertTrue(buttons.contains { $0.toolTip == language.activityMonitor || $0.title == language.activityMonitor })
            let play = try XCTUnwrap(buttons.first { $0.toolTip == language.playground })
            _ = play.sendAction(play.action, to: play.target)
            let playground = try XCTUnwrap(view.subviews.first { $0 is PlaygroundView })
            XCTAssertEqual(playground.frame, view.bounds)
            history.append(cpu: CPUUsage(user: 1, system: 1, idle: 8))
            view.update(history: history)
            view.closePlayground()
            XCTAssertEqual(ram.accessibilityValue() as? String, firstRAM)
            let summary = try XCTUnwrap(cpu.accessibilityValue() as? String)
            XCTAssertTrue(summary.contains("20.0%") && summary.contains("80.0%"))
            XCTAssertTrue(summary.contains(language.text("Last 2 samples", "最近 2 次取樣", "最近 2 次采样")))
        }
    }

    @MainActor
    func testSettingsOnlyExposeWholeMacIntervals() throws {
        _ = NSApplication.shared
        var prefs = Preferences()
        let view = SettingsView(preferences: prefs) { prefs = $0 }
        let controls = view.subviews.compactMap { $0 as? NSPopUpButton }
        for id in ["cpuProcessLimit", "ramProcessLimit", "processSeconds"] {
            XCTAssertFalse(controls.contains { $0.identifier?.rawValue == id })
        }
        for (id, index) in [("cpuSeconds", 0), ("ramSeconds", 7)] {
            let picker = try XCTUnwrap(controls.first { $0.identifier?.rawValue == id })
            XCTAssertTrue(view.bounds.contains(picker.frame))
            picker.selectItem(at: index)
            _ = picker.sendAction(picker.action, to: picker.target)
        }
        XCTAssertEqual(prefs.intervals.cpu, 1)
        XCTAssertEqual(prefs.intervals.ram, 60)
    }
}
