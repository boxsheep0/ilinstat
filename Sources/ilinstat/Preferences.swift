import Foundation

struct PollIntervals: Equatable {
    static let choices = [1, 2, 3, 5, 10, 15, 30, 60]

    var cpu = 2
    var ram = 5
    var processes = 2
}

struct Preferences: Equatable {
    var language: AppLanguage = .system
    var compactMenuBar = false
    var intervals = PollIntervals()

    init() {}

    init(defaults: UserDefaults) {
        language = AppLanguage(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        compactMenuBar = defaults.bool(forKey: "compactMenuBar")
        func seconds(_ key: String, fallback: Int) -> Int {
            let value = defaults.integer(forKey: key)
            return PollIntervals.choices.contains(value) ? value : fallback
        }
        intervals.cpu = seconds("cpuSeconds", fallback: intervals.cpu)
        intervals.ram = seconds("ramSeconds", fallback: intervals.ram)
        intervals.processes = seconds("processSeconds", fallback: intervals.processes)
    }

    func save(to defaults: UserDefaults) {
        defaults.set(language.rawValue, forKey: "language")
        defaults.set(compactMenuBar, forKey: "compactMenuBar")
        defaults.set(intervals.cpu, forKey: "cpuSeconds")
        defaults.set(intervals.ram, forKey: "ramSeconds")
        defaults.set(intervals.processes, forKey: "processSeconds")
    }
}
