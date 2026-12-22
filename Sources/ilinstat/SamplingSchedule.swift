import Dispatch

/// Both readings share a monotonic clock. At ten seconds they share a wakeup too.
struct SamplingSchedule {
    private let start: DispatchTime
    private var nextCPU = 0
    private var nextRAM = 0

    init(start: DispatchTime = .now()) { self.start = start }

    var deadline: DispatchTime { start + .seconds(min(nextCPU, nextRAM)) }

    mutating func due(at now: DispatchTime = .now()) -> (cpu: Bool, ram: Bool) {
        guard now >= start else { return (false, false) }
        let elapsed = Int((now.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000)
        let cpu = elapsed >= nextCPU
        let ram = elapsed >= nextRAM
        // Anchor to the original deadlines and skip missed reads after a stall.
        if cpu { nextCPU = (elapsed / 2 + 1) * 2 }
        if ram { nextRAM = (elapsed / 5 + 1) * 5 }
        return (cpu, ram)
    }
}
