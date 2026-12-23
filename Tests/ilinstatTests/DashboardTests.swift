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
    _ = NSApplication.shared
    let size = DashboardView(options: NSMenu(), language: .english, thermal: .nominal, onSettings: {}).frame.size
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
    let dashboard = DashboardView(options: NSMenu(), language: .traditional, thermal: .nominal, onSettings: {})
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
        let view = DashboardView(options: NSMenu(), language: language, thermal: .critical) { opened = true }
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let gear = try #require(buttons.first { $0.toolTip == language.settings })
        _ = gear.sendAction(gear.action, to: gear.target)
        #expect(opened)
        #expect(buttons.contains { $0.title == language.activityMonitor || $0.toolTip == language.activityMonitor })
        #expect(buttons.contains { $0.toolTip == language.playground })
        #expect(buttons.contains { $0.toolTip == language.options })
        let gb: UInt64 = 1_073_741_824
        view.update(cpu: CPUUsage(user: 100, system: 0, idle: 0),
                    ram: MemoryUsage(app: 150 * gb, wired: 120 * gb, compressed: 110 * gb, total: 512 * gb))
        let fields = view.subviews.flatMap { $0.subviews }.compactMap { $0 as? NSTextField }
        let labels = fields.filter { $0.identifier?.rawValue == "legendLabel" }
        let values = fields.filter { $0.identifier?.rawValue == "legendValue" }
        #expect(labels.map(\.stringValue) == language.cpuLabels + language.ramLabels)
        #expect(values.map(\.stringValue) == ["100.0%", "0.0%", "0.0%", "150.0 GB", "120.0 GB", "110.0 GB"])
        #expect(fields.contains { $0.stringValue == "380.0 / 512 GB" })
        for row in [labels, values] {
            for field in row {
                #expect(field.intrinsicContentSize.width <= field.frame.width)
                #expect(field.frame.maxX <= (field.superview?.bounds.width ?? 0))
            }
            for (left, right) in zip(row, row.dropFirst()) where left.superview === right.superview {
                #expect(left.frame.maxX < right.frame.minX)
            }
        }
    }
}

@MainActor
@Test func liveThermalHeader() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        let view = DashboardView(options: NSMenu(), language: language, thermal: .fair, onSettings: {})
        let field = try #require(view.subviews.first { $0.identifier?.rawValue == "thermalState" } as? NSTextField)
        let icon = try #require(view.subviews.compactMap { $0 as? NSImageView }.first)
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        #expect(field.stringValue == language.thermalLabel(.fair))
        #expect(view.frame.height <= 560)
        for state in MenuBarFormat.states {
            view.update(thermal: state)
            #expect(field.stringValue == language.thermalLabel(state))
            #expect(field.accessibilityLabel()?.contains(language.thermal) == true)
            #expect(icon.image?.isTemplate == true)
            #expect(field.intrinsicContentSize.width <= field.frame.width)
            #expect(buttons.allSatisfy { $0.frame.minX > field.frame.minX + field.intrinsicContentSize.width })
        }
        if #available(macOS 26.0, *) {
            #expect(buttons.count == 4)
            #expect(buttons.allSatisfy { $0.bezelStyle == .glass })
            let circles = buttons.filter { $0.borderShape == .circle }
            #expect(circles.count == (buttons.contains { $0.title == language.activityMonitor } ? 3 : 4))
            let settings = SettingsView(preferences: Preferences()) { _ in }
            #expect(settings.subviews.compactMap { $0 as? NSPopUpButton }.allSatisfy { $0.borderShape == .capsule })
        }
    }
}
