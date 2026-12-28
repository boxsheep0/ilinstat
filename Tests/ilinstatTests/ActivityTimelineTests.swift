import AppKit
import Testing
@testable import ilinstat

private func loadCPU(_ value: UInt64) -> CPUUsage {
    CPUUsage(user: value, system: 0, idle: 100 - value)
}

private func loadRAM(_ value: UInt64) -> MemoryUsage {
    MemoryUsage(app: value, wired: 0, compressed: 0, total: 100)
}

@MainActor private func withTimeline(_ body: (ActivityTimeline, UserDefaults, Date, Calendar) throws -> Void) throws {
    let key = "ilinstat.activity-tests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: key))
    defer { defaults.removePersistentDomain(forName: key) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
    let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 14)))
    try body(ActivityTimeline(defaults: defaults, calendar: calendar, at: date), defaults, date, calendar)
}

@MainActor @Test func fifteenMinutesFollowTheClockAndIndependentSchedules() throws {
    try withTimeline { timeline, _, date, _ in
        for i in 0...950 {
            let sample = date.addingTimeInterval(Double(i))
            timeline.record(cpu: loadCPU(i == 0 ? 100 : i == 500 ? 94 : 50), ram: i % 60 == 0 ? loadRAM(86) : nil,
                            thermal: i < 450 ? .nominal : .serious, at: sample)
        }
        #expect(timeline.cpu.count == 901)
        #expect(timeline.cpu.first?.date == date.addingTimeInterval(50))
        #expect(timeline.ram.count == 15)
        #expect(timeline.ram.first?.date == date.addingTimeInterval(60))
        #expect(timeline.cpu.max(by: { $0.percent < $1.percent })?.date == date.addingTimeInterval(500))
        #expect(timeline.thermal.map(\.state) == [.nominal, .serious])
        #expect(timeline.thermal.first?.end == date.addingTimeInterval(450))
        #expect(timeline.thermal.last?.start == date.addingTimeInterval(450))
        let now = date.addingTimeInterval(950)
        #expect(timeline.today(at: now).peakCPU == 100)
        #expect(timeline.today(at: now).active == 950)
        timeline.suspend(at: now)
        timeline.record(cpu: loadCPU(4), thermal: .serious, at: now.addingTimeInterval(12))
        #expect(timeline.cpu.last?.segment != timeline.cpu.dropLast().last?.segment)
        #expect(timeline.today(at: now.addingTimeInterval(12)).active == 950)
        timeline.record(cpu: loadCPU(7), thermal: .fair, at: now.addingTimeInterval(920))
        #expect(timeline.cpu.count == 1)
        #expect(timeline.ram.isEmpty)
        #expect(timeline.thermal.count == 1)
        #expect(timeline.today(at: now.addingTimeInterval(920)).active == 950)
        timeline.record(cpu: loadCPU(27), thermal: .serious, at: now)
        #expect(timeline.cpu.map(\.percent) == [27])
    }
}

@MainActor @Test func receiptSurvivesRelaunchWithoutCountingUnobservedTimeOrRepeatEvents() throws {
    try withTimeline { timeline, defaults, date, calendar in
        func t(_ offset: TimeInterval) -> Date { date.addingTimeInterval(offset) }
        timeline.record(cpu: loadCPU(80), ram: loadRAM(52), thermal: .serious, at: date)
        timeline.record(cpu: loadCPU(95), thermal: .serious, at: t(3))
        timeline.record(cpu: loadCPU(96), ram: loadRAM(92), thermal: .critical, at: t(5))
        timeline.record(cpu: loadCPU(98), thermal: .critical, at: t(10))
        timeline.suspend(at: t(11))
        let next = ActivityTimeline(defaults: defaults, calendar: calendar, at: t(100))
        #expect(next.cpu.isEmpty && next.ram.isEmpty && next.thermal.isEmpty)
        next.record(thermal: .critical, at: t(100))
        next.record(cpu: loadCPU(96), ram: loadRAM(20), thermal: .critical, at: t(103))
        next.record(cpu: loadCPU(79), thermal: .fair, at: t(104))
        let stats = next.today(at: t(108))
        #expect(stats.active == 19)
        #expect(stats.overtime == 12)
        #expect(stats.peakCPU == 98 && stats.peakRAM == 92)
        #expect(stats.flips == 1 && stats.sweats == 1)
        next.record(cpu: loadCPU(100), thermal: .critical, at: t(109))
        #expect(next.today(at: t(109)).flips == 2)
        #expect(next.today(at: t(109)).sweats == 2)
    }
}

@MainActor @Test func receiptSplitsMidnightAndDiscardsInvalidSamples() throws {
    try withTimeline { timeline, _, date, calendar in
        let midnight = try #require(calendar.dateInterval(of: .day, for: date)?.end)
        timeline.record(cpu: loadCPU(99), ram: loadRAM(52), thermal: .critical, at: midnight.addingTimeInterval(-20))
        let time = midnight.addingTimeInterval(6)
        timeline.record(cpu: loadCPU(96), ram: MemoryUsage(app: 0, wired: 0, compressed: 0, total: 0),
                        thermal: .critical, at: time)
        let totals = timeline.today(at: time)
        #expect(totals.day == midnight)
        #expect(totals.active == 6 && totals.overtime == 6)
        #expect(totals.flips == 0 && totals.sweats == 0)
        #expect(totals.peakCPU == 96 && totals.peakRAM == nil)
        #expect(timeline.ram.count == 1)
        timeline.record(cpu: .init(user: 0, system: 0, idle: 0), thermal: .nominal, at: time.addingTimeInterval(1))
        #expect(timeline.cpu.count == 2)
        timeline.suspend(at: time.addingTimeInterval(1))
        let followingDay = timeline.today(at: time.addingTimeInterval(86400))
        #expect(followingDay.active == 0 && followingDay.flips == 0)
        #expect(followingDay.peakCPU == nil && followingDay.peakRAM == nil)
    }
}

@MainActor @Test func processHistoryIsExplicitTimestampedAndNeverPersisted() throws {
    try withTimeline { timeline, defaults, date, _ in
        let secret = ProcessReading(pid: 42, name: "Private Test App", value: 50)
        timeline.record(cpu: loadCPU(39), thermal: .fair, at: date)
        timeline.recordLeaders(cpu: secret, ram: secret, at: date)
        #expect(!timeline.recordsProcesses && timeline.leaders.isEmpty)
        timeline.recordsProcesses = true
        timeline.recordLeaders(cpu: nil, ram: secret, at: date.addingTimeInterval(10))
        #expect(timeline.leaders.first?.cpu == nil)
        #expect(timeline.leaders.first?.ram?.name == secret.name)
        #expect(timeline.leaders.first?.date == date.addingTimeInterval(10))
        #expect(timeline.cpu.last?.date == date)
        timeline.suspend(at: date.addingTimeInterval(11))
        let data = try #require(defaults.data(forKey: "dailyTotals"))
        #expect(!String(decoding: data, as: UTF8.self).contains(secret.name))
        timeline.record(thermal: .fair, at: date.addingTimeInterval(100))
        timeline.recordLeaders(cpu: secret, ram: secret, at: date.addingTimeInterval(12))
        #expect(timeline.leaders.count == 1)
        timeline.recordsProcesses = false
        #expect(timeline.leaders.isEmpty)
        timeline.recordsProcesses = true
        timeline.recordLeaders(cpu: secret, ram: nil, at: date.addingTimeInterval(101))
        timeline.record(thermal: .fair, at: date.addingTimeInterval(1_002))
        #expect(timeline.leaders.isEmpty)
    }
}

@MainActor @Test func liveReceiptAndHistoryAreAccessibleAndIsolatedFromGames() throws {
    _ = NSApplication.shared
    try withTimeline { timeline, _, _, _ in
        let date = Date()
        timeline.record(cpu: loadCPU(100), ram: loadRAM(94), thermal: .critical, at: date)
        for language in [AppLanguage.english, .traditional, .simplified] {
            var back = false
            let view = HistoryDetailView(cpu: true, language: language, timeline: timeline) { back = true }
            let button = try #require(view.subviews.compactMap { $0 as? NSButton }.first)
            _ = button.sendAction(button.action, to: button.target)
            #expect(back)
            let texts = view.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
            #expect(texts.contains(language.thermalLabel(.critical)))
            #expect(texts.contains("100.0%"))
            let playground = PlaygroundView(frame: NSRect(x: 0, y: 0, width: 392, height: 546), language: language,
                                            interval: 2, thermal: .critical, ranking: nil, sampling: false) {}
            playground.timeline = timeline
            let tabs = try #require(playground.subviews.compactMap { $0 as? NSSegmentedControl }.first)
            #expect(tabs.segmentCount == 4)
            tabs.selectedSegment = 3
            _ = tabs.sendAction(tabs.action, to: tabs.target)
            let page = try #require(playground.subviews.compactMap { $0 as? DailyReceiptView }.first)
            let ticket = try #require(page.subviews.compactMap { $0 as? DailyTicket }.first)
            let value = try #require(ticket.accessibilityValue() as? String)
            #expect(value.contains("100%") && value.contains("94%") && value.contains("× 1"))
            let image = try #require(ticket.snapshot())
            #expect(image.representations.first?.pixelsWide == 1104)
            #expect(image.representations.first?.pixelsHigh == 1284)
            tabs.selectedSegment = 0
            _ = tabs.sendAction(tabs.action, to: tabs.target)
            #expect(page.superview == nil)
            #expect(playground.subviews.contains { $0 is CafeView })
        }
    }
}
