import Foundation

/// The sampler already resolves ties and guards against PID reuse between
/// consecutive readings. A race uses exactly that order and only the next lap.
struct CPUCup {
    struct Score: Equatable {
        private(set) var streak = 0
        private(set) var best = 0

        init(streak: Int = 0, best: Int = 0) {
            self.streak = max(0, streak)
            self.best = max(self.streak, best)
        }

        mutating func record(win: Bool) {
            streak = win ? min(streak, Int.max - 1) + 1 : 0
            best = max(best, streak)
        }
    }

    enum Result: Equatable {
        case win, loss, upset, void
    }

    private(set) var score: Score
    private(set) var runners: [ProcessReading] = []
    private(set) var pick: pid_t?
    private(set) var finish: [ProcessReading] = []
    private(set) var result: Result?
    private var latest: [ProcessReading]?
    private var sampling = false
    private var ignoreSample = false

    init(score: Score = Score()) { self.score = score }

    var warmingUp: Bool { latest == nil }
    var winner: ProcessReading? { finish.first }

    mutating func sampleWillBegin() { sampling = true }

    mutating func choose(_ pid: pid_t) {
        guard pick == nil, runners.contains(where: { $0.pid == pid }) else { return }
        pick = pid
        // A process walk begun before the click cannot decide the outcome.
        ignoreSample = sampling
    }

    mutating func update(_ cpu: [ProcessReading]?) {
        defer {
            sampling = false
            ignoreSample = false
        }
        guard let cpu else { return }
        let rows = Array(cpu.prefix(5))
        latest = rows
        guard let pick else {
            runners = rows
            return
        }
        guard result == nil, !ignoreSample else { return }
        #if APP_STORE
        finish = rows.filter(StorePlayground.matches)
        #else
        finish = rows
        #endif
        guard let winner else {
            result = .void
            return
        }
        if winner.pid == pick {
            result = .win
        } else {
            result = runners.contains { $0.pid == winner.pid } ? .loss : .upset
        }
        score.record(win: winner.pid == pick)
    }

    mutating func replay() {
        guard result != nil else { return }
        pick = nil
        finish = []
        result = nil
        runners = latest ?? []
    }
}

// Keep process names and PIDs in memory only.
extension CPUCup.Score {
    init(defaults: UserDefaults) {
        self.init(streak: defaults.integer(forKey: "cupStreak"), best: defaults.integer(forKey: "cupBest"))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(streak, forKey: "cupStreak")
        defaults.set(best, forKey: "cupBest")
    }
}
