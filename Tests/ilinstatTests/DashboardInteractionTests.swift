#if !APP_STORE
import AppKit
import CoreText
import Testing
@testable import ilinstat

@Test func rankAllProcessesBeforeSelectingAppLeaders() throws {
    let first = "/Applications/Browser.app"
    let other = "/Volumes/Other/Browser.app"
    var raw = ProcessSampler(processors: 1)
    var grouped = ProcessSampler(processors: 1, groupByApp: true)
    var before: [pid_t: ProcessSampler.Sample] = [:]
    var after: [pid_t: ProcessSampler.Sample] = [:]
    for pid: pid_t in 1...11 {
        let value = pid <= 5 ? UInt64(51 - pid) : pid <= 9 ? 18 : pid == 10 ? 52 : 0
        before[pid] = .init(start: 10, time: 100, cpu: 12, footprint: 0)
        after[pid] = .init(start: 10, time: 200, cpu: 12 + value, footprint: value)
    }
    func describe(_ pid: pid_t, value: Double) -> ProcessReading {
        ProcessReading(pid: pid, name: "Helper", value: value,
                       appPath: pid <= 5 ? nil : pid == 10 ? other : first)
    }
    _ = raw.rank(before, describe: describe)
    let warmup = grouped.rank(before, describe: describe)
    #expect(warmup.groupedCPU == nil)
    let direct = raw.rank(after, describe: describe)
    let ranking = grouped.rank(after, describe: describe)
    #expect(direct.groupedCPU == nil && direct.groupedRAM == nil)
    #expect(ranking.cpu?.map(\.pid) == direct.cpu?.map(\.pid))
    #expect(ranking.ram.map(\.pid) == direct.ram.map(\.pid))
    #expect(ranking.leadingCPU?.pid == 10 && ranking.leadingRAM?.pid == 10)
    let cpu = try #require(ranking.groupedCPU)
    let ram = try #require(ranking.groupedRAM)
    for top in [cpu, ram] {
        #expect(top.map(\.value) == [72, 52, 50, 49, 48])
        #expect(top[0].appPath == first && top[1].appPath == other)
        #expect(top[0].name == "Browser")
        #expect(top[0].children.map(\.pid) == [6, 7, 8, 9, 11])
        #expect(top[0].children.reduce(0) { $0 + $1.value } == top[0].value)
        #expect(top[2...].map(\.pid) == [1, 2, 3])
    }
}

@MainActor
private func visible(_ view: NSView) -> [NSView] {
    if view.isHidden { return [] }
    return [view] + view.subviews.flatMap { visible($0) }
}

@MainActor
private func click(_ id: String, in view: NSView) throws {
    let button = try #require(visible(view).compactMap { $0 as? NSButton }
        .first { $0.identifier?.rawValue == id })
    #expect(button.isEnabled && button.accessibilityLabel()?.isEmpty == false)
    _ = button.sendAction(button.action, to: button.target)
}

@MainActor
@Test func dashboardsUsePressureSignalsRatherThanMemoryOccupancy() throws {
    _ = NSApplication.shared
    #expect(MemoryPressure(event: []) == .unknown)
    #expect(MemoryPressure(event: [.normal, .warning]) == .unknown)
    #expect(MemoryPressure(event: .normal) == .normal)
    #expect(MemoryPressure(event: .warning) == .warning)
    #expect(MemoryPressure(event: .critical) == .critical)
    for language in [AppLanguage.english, .traditional, .simplified] {
        let view = DashboardView(options: NSMenu(), language: language, thermal: .nominal) {}
        let label = try #require(visible(view).first { $0.identifier?.rawValue == "memoryPressure" } as? NSTextField)
        let gb: UInt64 = 1_073_741_824
        for level in [MemoryPressure.unknown, .normal, .warning, .critical] {
            view.update(pressure: level)
            let before = label.stringValue
            view.update(cpu: nil, ram: MemoryUsage(app: 380 * gb, wired: 0, compressed: 0, total: 512 * gb))
            #expect(label.stringValue == before)
            #expect(label.accessibilityLabel()?.contains(level.label(language)) == true)
            #expect(label.intrinsicContentSize.width <= label.frame.width)
            let capacity = try #require(visible(view).compactMap { $0 as? NSTextField }
                .first { $0.stringValue == "380.0 / 512 GB" })
            #expect(capacity.frame.minX > label.frame.maxX)
            #expect(capacity.intrinsicContentSize.width <= capacity.frame.width)
        }
    }
}

@MainActor
@Test func pressureAndHeadingAlignAcrossScriptsAndLatinFonts() throws {
    _ = NSApplication.shared
    for family in ["Avenir", "Avenir Next", "Futura"] {
        let fonts = ReadingFonts(.init(latin: family))
        for language in [AppLanguage.traditional, .english, .simplified] {
            let view = DashboardView(options: NSMenu(), language: language, thermal: .nominal, fonts: fonts) {}
            let ram = try #require(view.subviews.first { $0.accessibilityLabel() == "RAM" })
            let heading = try #require(ram.subviews.first { $0.identifier?.rawValue == "usageHeading" } as? NSTextField)
            let dot = try #require(ram.subviews.first { $0.identifier?.rawValue == "pressureDot" })
            let pressure = try #require(ram.subviews.first { $0.identifier?.rawValue == "memoryPressure" } as? NSTextField)
            #expect(heading.frame.maxX < dot.frame.minX && dot.frame.maxX < pressure.frame.minX)
            for state in [MemoryPressure.normal, .critical] {
                view.update(pressure: state)
                for field in [heading, pressure] {
                    // The text field's frame includes unused space above and below the glyphs.
                    let line = CTLineCreateWithAttributedString(field.attributedStringValue)
                    let baseline = field.frame.minY + field.firstBaselineOffsetFromTop
                    let center = baseline - CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).midY
                    #expect(abs(center - dot.frame.midY) <= 1, "\(family) \(field.stringValue)")
                }
            }
        }
    }
}

@MainActor
@Test func pinAndPauseKeepLiveReadingsAndResumeAtLatestResult() throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let view = DashboardView(options: NSMenu(), language: .traditional, thermal: .nominal) {}
    let panel = MenuBarPanel(anchor: NSRect(x: screen.frame.midX, y: screen.frame.maxY, width: 100, height: 22),
                             screen: screen, body: view)
    defer { panel.close() }
    #expect(!panel.pinned)
    let ordinary = panel.collectionBehavior
    #expect(ordinary.contains(.moveToActiveSpace) && !ordinary.contains(.canJoinAllSpaces))
    try click("pinPanel", in: view)
    #expect(panel.pinned)
    #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
    #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
    #expect(!panel.collectionBehavior.contains(.moveToActiveSpace))
    try click("pinPanel", in: view)
    #expect(!panel.pinned)
    #expect(panel.collectionBehavior == ordinary)
    func send(_ name: String) {
        let row = ProcessReading(pid: 2, name: name, value: 10)
        view.update(processes: .init(cpu: [row], ram: [row]))
    }
    func text() -> [String] {
        visible(view).compactMap { ($0 as? NSTextField)?.stringValue }
    }
    send("Initial")
    try click("pauseRankings", in: view)
    send("Second")
    view.update(cpu: CPUUsage(user: 8, system: 1, idle: 1), ram: nil)
    #expect(text().contains("90%"))
    #expect(text().filter { $0 == "Initial" }.count == 2 && !text().contains("Second"))
    send("Newest")
    try click("pauseRankings", in: view)
    #expect(text().filter { $0 == "Newest" }.count == 2 && !text().contains("Initial"))
}

@MainActor
@Test func processGroupDrillsDownAndCollapsesWithinItsOwnSection() throws {
    _ = NSApplication.shared
    let view = DashboardView(options: NSMenu(), language: .english, thermal: .nominal) {}
    let size = view.frame.size
    let helper = ProcessReading(pid: 1, name: "First", value: 1)
    let second = ProcessReading(pid: 2, name: "Second", value: 2)
    let memory = ProcessReading(pid: 3, name: "Memory leader", value: 3)
    let app = ProcessReading(pid: 2, name: "Editor", value: 3, appPath: "/Applications/Editor.app",
                             children: [second, helper])
    view.update(processes: .init(cpu: [second, helper], ram: [memory], groupedCPU: [app]))
    func fields() -> [String] { visible(view).compactMap { ($0 as? NSTextField)?.stringValue } }
    #expect(fields().contains("Editor") && !fields().contains("Second"))
    try click("toggleGroup", in: view)
    #expect(fields().contains("First") && fields().contains("Second") && fields().contains("Memory leader"))
    #expect(view.frame.size == size)
    try click("toggleGroup", in: view)
    #expect(!fields().contains("First"))
    try click("toggleGroup", in: view)
    view.update(processes: .init(cpu: [], ram: [memory], groupedCPU: []))
    #expect(!fields().contains("Editor") && !fields().contains("First"))
    #expect(fields().contains("Memory leader"))
}

@MainActor
@Test func rapidGroupTogglesKeepTheOtherRankingLive() throws {
    _ = NSApplication.shared
    let view = DashboardView(options: NSMenu(), language: .english, thermal: .nominal) {}
    let cpu = try #require(view.subviews.first { $0.accessibilityLabel() == "CPU" })
    let ram = try #require(view.subviews.first { $0.accessibilityLabel() == "RAM" })
    func sample(_ name: String) {
        let child = ProcessReading(pid: 1, name: name, value: 1)
        let main = ProcessReading(pid: 2, name: "Main", value: 2)
        let app = ProcessReading(pid: 2, name: "Editor", value: 3, appPath: "/Applications/Editor.app",
                                 children: [main, child])
        view.update(processes: .init(cpu: [main, child], ram: [main, child], groupedCPU: [app], groupedRAM: [app]))
    }
    func names(_ section: NSView) -> [String] {
        visible(section).compactMap { ($0 as? NSTextField)?.stringValue }
    }
    sample("First")
    try click("toggleGroup", in: ram)
    try click("toggleGroup", in: cpu)
    try click("toggleGroup", in: cpu)
    sample("Second")
    #expect(!names(cpu).contains("Second"))
    #expect(names(ram).contains("Second") && !names(ram).contains("First"))
    try click("toggleGroup", in: cpu)
    try click("toggleGroup", in: ram)
    #expect(names(cpu).contains("Second") && !names(ram).contains("Second"))
}

@MainActor
@Test func usageRingsOpenCorrectPageAndRestoreTheDashboard() throws {
    _ = NSApplication.shared
    let view = DashboardView(options: NSMenu(), language: .simplified, thermal: .nominal) {}
    var requests: [Bool] = []
    var back: (() -> Void)?
    view.makeHistoryView = { cpu, onBack in
        requests.append(cpu)
        back = onBack
        return NSView(frame: NSRect(x: 0, y: 0, width: 392, height: 348))
    }
    for ring in ["CPUHistoryButton", "RAMHistoryButton"] {
        let button = try #require(visible(view).first { $0.identifier?.rawValue == ring } as? NSButton)
        let section = try #require(button.superview)
        let cue = try #require(section.subviews.first { $0.identifier?.rawValue == "historyCue" } as? NSImageView)
        #expect(!cue.isHidden && cue.image != nil && !cue.isAccessibilityElement())
        #expect(button.frame.contains(cue.frame))
        for frame in [button.frame, cue.frame] {
            let point = section.convert(NSPoint(x: frame.midX, y: frame.midY), to: view)
            #expect(section.hitTest(point) === button)
        }
        try click(ring, in: view)
        #expect(view.historyView?.frame.height == 348 && view.frame.height == 348)
        back?()
        #expect(view.historyView == nil && view.frame.height == 546)
    }
    #expect(requests == [true, false])
}
#endif
