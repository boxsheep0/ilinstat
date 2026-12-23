import AppKit
import Testing
@testable import ilinstat

@MainActor
@Test func playgroundNavigationKeepsOneLiveDashboard() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        let dashboard = DashboardView(options: NSMenu(), language: language, thermal: .nominal,
                                      labels: ThermalPersonality.cat.labels(in: language), processInterval: 60) {}
        let start = try #require(dashboard.subviews.compactMap { $0 as? NSButton }
            .first { $0.toolTip == language.playground })
        let before = dashboard.subviews
        let initial = ProcessReading(pid: 101, name: "Editor", value: 14)
        dashboard.update(processes: ProcessRanking(cpu: [initial], ram: []))
        dashboard.sampleWillBegin()
        _ = start.sendAction(start.action, to: start.target)
        let playground = try #require(dashboard.subviews.compactMap { $0 as? PlaygroundView }.first)
        #expect(before.allSatisfy { $0.isHidden })
        #expect(playground.frame == dashboard.bounds)
        let tabs = try #require(playground.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let back = try #require(playground.subviews.compactMap { $0 as? NSButton }.first)
        #expect(tabs.segmentCount == 3)
        #expect(tabs.selectedSegment == 0)
        #expect(back.toolTip == language.dashboard)
        let cafe = try #require(playground.subviews.compactMap { $0 as? CafeView }.first)
        let receipt = try #require(cafe.subviews.first { $0.identifier?.rawValue == "cafeReceipt" })
        #expect((receipt.accessibilityValue() as? String)?.contains("Editor") == true)
        dashboard.update(thermal: .serious)
        #expect((receipt.accessibilityValue() as? String)?.contains(language.thermalLabel(.serious)) == true)

        func select(_ index: Int) {
            tabs.selectedSegment = index
            _ = tabs.sendAction(tabs.action, to: tabs.target)
            #expect(playground.subviews.allSatisfy { playground.bounds.contains($0.frame) })
        }
        select(1)
        #expect(cafe.superview == nil)
        #expect(playground.subviews.contains { $0 is CupView })
        let current = ProcessReading(pid: 102, name: "Player", value: 20)
        dashboard.update(processes: ProcessRanking(cpu: [current], ram: []))
        select(2)
        #expect(!playground.subviews.contains { $0 is CupView })
        #expect(playground.subviews.contains { $0 is QuintetView })
        dashboard.sampleWillBegin()
        dashboard.update(processes: ProcessRanking(cpu: [current], ram: [
            ProcessReading(pid: 103, name: "Pictures", value: 1_048_576)
        ]))
        select(0)
        let next = try #require(playground.subviews.compactMap { $0 as? CafeView }.first)
        let order = try #require(next.subviews.first { $0.identifier?.rawValue == "cafeReceipt" })
        #expect((order.accessibilityValue() as? String)?.contains("Player") == true)
        #expect((order.accessibilityValue() as? String)?.contains("Pictures") == true)
        _ = back.sendAction(back.action, to: back.target)
        #expect(playground.superview == nil)
        #expect(dashboard.subviews == before)
        #expect(before.allSatisfy { !$0.isHidden })
        let heat = try #require(dashboard.subviews.first { $0.identifier?.rawValue == "thermalState" } as? NSTextField)
        #expect(heat.stringValue == ThermalPersonality.cat.labels(in: language)[.serious])
        func texts(_ view: NSView) -> [String] {
            if view.isHidden { return [] }
            if let label = view as? NSTextField { return [label.stringValue] }
            return view.subviews.flatMap { texts($0) }
        }
        let restored = texts(dashboard)
        #expect(restored.contains("Player") && restored.contains("Pictures") && !restored.contains("Editor"))
    }
}
