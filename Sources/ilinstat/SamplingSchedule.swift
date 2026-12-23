import Dispatch

/// One monotonic clock coalesces readings and skips missed deadlines after stalls.
struct SamplingSchedule {
    private let start: DispatchTime
    private let intervals: PollIntervals
    private var nextCPU = 0
    private var nextRAM = 0
    private var nextProcesses: Int?

    init(start: DispatchTime = .now(), intervals: PollIntervals = .init(), includeProcesses: Bool = false) {
        self.start = start
        self.intervals = intervals
        nextProcesses = includeProcesses ? 0 : nil
    }

    var deadline: DispatchTime {
        start + .seconds(min(nextCPU, nextRAM, nextProcesses ?? .max))
    }

    mutating func stopProcesses() { nextProcesses = nil }

    // If Mach still has the baseline, retry once before a long configured interval.
    mutating func retryFirstCPU(at now: DispatchTime = .now()) {
        if now < start + .seconds(1) { nextCPU = 1 }
    }

    mutating func due(at now: DispatchTime = .now()) -> (cpu: Bool, ram: Bool, processes: Bool) {
        guard now >= start else { return (false, false, false) }
        let elapsed = Int((now.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000)
        func next(_ seconds: Int) -> Int { (elapsed / seconds + 1) * seconds }
        let cpu = elapsed >= nextCPU
        let ram = elapsed >= nextRAM
        let processes = elapsed >= (nextProcesses ?? .max)
        if cpu { nextCPU = next(intervals.cpu) }
        if ram { nextRAM = next(intervals.ram) }
        if processes { nextProcesses = next(intervals.processes) }
        return (cpu, ram, processes)
    }
}
