import Dispatch

/// One monotonic clock coalesces readings and skips missed deadlines after stalls.
struct SamplingSchedule {
    private let start: DispatchTime
    private let intervals: PollIntervals
    private var nextCPU = 0
    private var nextRAM = 0
    private var nextProcesses: DispatchTime?
    private var processSeconds: Int

    init(start: DispatchTime = .now(), intervals: PollIntervals = .init(), includeProcesses: Bool = false) {
        self.start = start
        self.intervals = intervals
        nextProcesses = includeProcesses ? start : nil
        processSeconds = intervals.processes
    }

    var deadline: DispatchTime {
        min(start + .seconds(min(nextCPU, nextRAM)), nextProcesses ?? .distantFuture)
    }

    mutating func stopProcesses() { nextProcesses = nil }

    // Opening the panel shouldn't take an extra whole-Mac sample or reset the CPU baseline.
    mutating func startProcesses(at first: DispatchTime, every seconds: Int) {
        nextProcesses = first
        processSeconds = seconds
    }

    // If Mach still has the baseline, retry once before a long configured interval.
    mutating func retryFirstCPU(at now: DispatchTime = .now()) {
        if now < start + .seconds(1) { nextCPU = 1 }
    }

    mutating func due(at now: DispatchTime = .now()) -> (cpu: Bool, ram: Bool, processes: Bool) {
        let processes = nextProcesses.map { now >= $0 } ?? false
        if let tick = nextProcesses, processes {
            let late = Int((now.uptimeNanoseconds - tick.uptimeNanoseconds) / 1_000_000_000)
            nextProcesses = tick + .seconds((late / processSeconds + 1) * processSeconds)
        }
        guard now >= start else { return (false, false, processes) }
        let elapsed = Int((now.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000)
        func next(_ seconds: Int) -> Int { (elapsed / seconds + 1) * seconds }
        let cpu = elapsed >= nextCPU
        let ram = elapsed >= nextRAM
        if cpu { nextCPU = next(intervals.cpu) }
        if ram { nextRAM = next(intervals.ram) }
        return (cpu, ram, processes)
    }
}
