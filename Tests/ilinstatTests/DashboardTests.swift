import AppKit
import Testing
@testable import ilinstat

@Test func dashboardFormatting() {
    #expect(DashboardFormat.cpu(0) == "0.0%")
    #expect(DashboardFormat.cpu(0.01) == "<0.1%")
    #expect(DashboardFormat.cpu(12.34) == "12.3%")
    #expect(DashboardFormat.memory(0) == "0 MB")
    #expect(DashboardFormat.memory(45_056) == "<1 MB")
    #expect(DashboardFormat.memory(512 * 1_048_576) == "512 MB")
    #expect(DashboardFormat.memory(1_073_741_824) == "1.0 GB")
    let gb: UInt64 = 1_073_741_824
    let ram = MemoryUsage(app: gb, wired: gb, compressed: gb / 2, total: 16 * gb)
    #expect(DashboardFormat.capacity(ram) == "2.5 / 16 GB")
}

@MainActor
@Test func dashboardPlacement() {
    let size = NSSize(width: 364, height: 498)
    let visible = NSRect(x: -1280, y: 60, width: 1280, height: 720)
    for x in [-1280, -950, -160] {
        let button = NSRect(x: x, y: 780, width: 160, height: 22)
        let panel = DashboardPanel.placement(anchor: button, visible: visible, size: size)
        #expect(visible.contains(panel))
        #expect(panel.maxY < button.minY)
        #expect(panel.size == size)
        if x == -950 { #expect(panel.midX == button.midX) }
    }
    let small = NSRect(x: 0, y: 0, width: 700, height: 410)
    let button = NSRect(x: 50, y: 410, width: 160, height: 22)
    let panel = DashboardPanel.placement(anchor: button, visible: small, size: size)
    #expect(small.contains(panel))
    #expect(panel.height < size.height)
}

@MainActor
@Test func dashboardRowsAndWarmup() {
    _ = NSApplication.shared
    let dashboard = DashboardView(options: NSMenu(), language: .traditional, onSettings: {})
    func fields(_ view: NSView) -> [NSTextField] {
        if view.isHidden { return [] }
        if let label = view as? NSTextField { return [label] }
        return view.subviews.flatMap { fields($0) }
    }
    let first = ProcessReading(pid: 123, name: "Helper", value: 512 * 1_048_576)
    let second = ProcessReading(pid: 456, name: "Helper", value: 256 * 1_048_576)
    dashboard.update(processes: ProcessRanking(cpu: nil, ram: [first, second]))
    let warming = fields(dashboard).map(\.stringValue)
    #expect(warming.contains("取樣中…"))
    #expect(warming.contains("123") && warming.contains("456"))
    #expect(warming.contains("512 MB") && warming.contains("256 MB"))

    let active = ProcessReading(pid: 789, name: "Python", value: 7.8)
    dashboard.update(processes: ProcessRanking(cpu: [active], ram: [first]))
    let labels = fields(dashboard)
    let text = labels.map(\.stringValue)
    #expect(!text.contains("取樣中…"))
    #expect(text.contains("7.8%") && text.contains("Python"))
    #expect(!text.contains("123") && !text.contains("456") && !text.contains("256 MB"))
    for field in labels where ["Python", "Helper"].contains(field.stringValue) {
        #expect(field.frame.width > field.intrinsicContentSize.width)
    }

    dashboard.update(processes: ProcessRanking(cpu: [], ram: []))
    let empty = fields(dashboard).map(\.stringValue)
    #expect(!empty.contains("Python") && !empty.contains("Helper"))
    #expect(empty.filter { $0 == "暫無程序資料" }.count == 2)
}

@MainActor
@Test func localizedDashboardFits() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        var opened = false
        let view = DashboardView(options: NSMenu(), language: language) { opened = true }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let gear = try #require(buttons.first { $0.toolTip == language.settings })
        _ = gear.sendAction(gear.action, to: gear.target)
        #expect(opened)
        #expect(buttons.contains { $0.title == language.activityMonitor })
        #expect(buttons.contains { $0.toolTip == language.options })
        let gb: UInt64 = 1_073_741_824
        view.update(cpu: CPUUsage(user: 100, system: 0, idle: 0),
                    ram: MemoryUsage(app: 150 * gb, wired: 120 * gb, compressed: 110 * gb, total: 512 * gb))
        for labels in [language.cpuLabels, language.ramLabels] {
            let legend = view.subviews.flatMap { $0.subviews }.compactMap { $0 as? NSTextField }.filter { field in
                labels.contains { field.stringValue.hasPrefix($0 + "  ") }
            }
            try #require(legend.count == 3)
            for (left, right) in zip(legend, legend.dropFirst()) {
                #expect(left.frame.maxX + 11 <= right.frame.minX)
            }
            #expect(legend[2].frame.maxX <= (legend[2].superview?.bounds.width ?? 0) + 1)
        }
    }
}
