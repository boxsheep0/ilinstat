import Foundation

/// Only the day's counters are persisted. Neither chart points nor process names leave memory.
struct DayTotals: Codable, Equatable {
    let day: Date
    var active: TimeInterval = 0
    var overtime: TimeInterval = 0
    var peakCPU: Int?
    var peakRAM: Int?
    var flips = 0
    var sweats = 0
    fileprivate var flipping = false
    fileprivate var sweating = false

    fileprivate mutating func observe(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState) {
        if let cpu {
            peakCPU = max(peakCPU ?? 0, cpu)
            if cpu >= 96 && !flipping { flips += 1 }
            flipping = cpu >= 96
        }
        if let ram { peakRAM = max(peakRAM ?? 0, ram) }
        if thermal == .critical && !sweating { sweats += 1 }
        sweating = thermal == .critical
    }
}

@MainActor protocol TimelineObserver: AnyObject {
    func refreshTimeline()
}

@MainActor
final class ActivityTimeline {
    struct Point {
        let date: Date
        let percent: Double
        let segment: Int
    }
    struct ThermalSpan {
        let start: Date
        var end: Date
        let state: ProcessInfo.ThermalState
    }

    static let window: TimeInterval = 15 * 60
    // The longest selectable interval is 60 s. Allow some timer coalescing.
    static let maxGap: TimeInterval = 75
    private static let key = "dailyTotals"
    private let defaults: UserDefaults
    private let calendar: Calendar
    private var totals: DayTotals
    private var lastRecord: Date?
    private var lastSaved: Date?
    private var busySince: Date?
    private var segment = 0
    private var segmentStart = Date.distantPast
    private(set) var cpu: [Point] = []
    private(set) var ram: [Point] = []
    private(set) var thermal: [ThermalSpan] = []
    // Only one detail page (a chart or the receipt) can be on screen at a time.
    weak var observer: TimelineObserver?

    init(defaults: UserDefaults, calendar: Calendar = .autoupdatingCurrent, at date: Date = Date()) {
        self.defaults = defaults
        self.calendar = calendar
        let day = calendar.startOfDay(for: date)
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(DayTotals.self, from: data), saved.day == day {
            totals = saved
        } else {
            totals = DayTotals(day: day)
        }
    }

    /// Credit only observed time. In particular, never carry an active timer across a relaunch.
    func today(at date: Date = Date()) -> DayTotals {
        let day = calendar.startOfDay(for: date)
        var result = totals.day == day ? totals : DayTotals(day: day)
        guard let lastRecord, date >= lastRecord, date.timeIntervalSince(lastRecord) <= Self.maxGap else {
            return result
        }
        if day != totals.day {
            // A hot machine crossing midnight hasn't entered the condition a second time.
            result.flipping = totals.flipping
            result.sweating = totals.sweating
        }
        let start = max(day, lastRecord)
        result.active += date.timeIntervalSince(start)
        if let busySince {
            // Stop carrying high load forward if CPU readings have failed.
            result.overtime += max(0, min(date, busySince.addingTimeInterval(Self.maxGap)).timeIntervalSince(start))
        }
        return result
    }

    func record(cpu: CPUUsage? = nil, ram: MemoryUsage? = nil,
                thermal state: ProcessInfo.ThermalState, at date: Date = Date()) {
        if let lastPoint = thermal.last, date < lastPoint.end {
            self.cpu.removeAll()
            self.ram.removeAll()
            thermal.removeAll()
            #if !APP_STORE
            leaders.removeAll()
            #endif
        }
        let start = lastRecord.map { date < $0 || date.timeIntervalSince($0) > Self.maxGap } ?? true
        if start {
            segment += 1
            segmentStart = date
            busySince = nil
        }
        let previous = totals
        totals = today(at: date)
        let cpu = cpu.flatMap { $0.total > 0 ? $0 : nil }
        let ram = ram.flatMap { $0.total > 0 ? $0 : nil }
        if let cpu {
            self.cpu.append(Point(date: date, percent: 100 * Double(cpu.user + cpu.system) / Double(cpu.total),
                                  segment: segment))
            busySince = cpu.percent >= 80 ? date : nil
        }
        if let ram {
            self.ram.append(Point(date: date, percent: 100 * Double(ram.used) / Double(ram.total), segment: segment))
        }
        if !start && !thermal.isEmpty { thermal[thermal.count - 1].end = date }
        if start || thermal.last?.state != state {
            thermal.append(ThermalSpan(start: date, end: date, state: state))
        }
        lastRecord = date
        prune(at: date)
        totals.observe(cpu: cpu?.percent, ram: ram?.percent, thermal: state)
        // Coalesce regular checkpoints. Event transitions and a clean exit are saved immediately.
        if previous.day != totals.day || previous.flipping != totals.flipping || previous.sweating != totals.sweating ||
            lastSaved.map({ abs(date.timeIntervalSince($0)) >= 60 }) ?? true {
            save(at: date)
        }
        observer?.refreshTimeline()
    }

    func suspend(at date: Date = Date()) {
        guard let lastRecord else { return }
        totals = today(at: date)
        if date >= lastRecord, date.timeIntervalSince(lastRecord) <= Self.maxGap, !thermal.isEmpty {
            thermal[thermal.count - 1].end = date
        }
        self.lastRecord = nil
        busySince = nil
        prune(at: date)
        save(at: date)
    }

    private func save(at date: Date) {
        if let data = try? JSONEncoder().encode(totals) {
            defaults.set(data, forKey: Self.key)
            lastSaved = date
        }
    }

    private func prune(at date: Date) {
        let cutoff = date.addingTimeInterval(-Self.window)
        while let first = cpu.first, first.date < cutoff { cpu.removeFirst() }
        while let first = ram.first, first.date < cutoff { ram.removeFirst() }
        while let first = thermal.first, first.end < cutoff { thermal.removeFirst() }
        #if !APP_STORE
        while let first = leaders.first, first.date < cutoff { leaders.removeFirst() }
        #endif
    }

    #if !APP_STORE
    struct LeaderSample {
        struct Entry {
            let name: String
            let value: Double

            init?(_ reading: ProcessReading?) {
                guard let reading else { return nil }
                name = reading.name
                value = reading.value
            }
        }
        let date: Date
        let cpu: Entry?
        let ram: Entry?
    }
    private(set) var leaders: [LeaderSample] = []
    var recordsProcesses = false {
        didSet {
            if !recordsProcesses { leaders.removeAll() }
            observer?.refreshTimeline()
        }
    }

    func recordLeaders(cpu: ProcessReading?, ram: ProcessReading?, at date: Date) {
        guard recordsProcesses, let lastRecord, date >= segmentStart, date >= lastRecord.addingTimeInterval(-Self.window),
              leaders.last.map({ date > $0.date }) ?? true else { return }
        leaders.append(LeaderSample(date: date, cpu: .init(cpu), ram: .init(ram)))
        prune(at: max(date, lastRecord))
        observer?.refreshTimeline()
    }
    #endif
}
