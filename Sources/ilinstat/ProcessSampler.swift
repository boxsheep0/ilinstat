import Darwin
import Foundation

struct ProcessReading: Sendable {
    let pid: pid_t
    let name: String
    let value: Double
    var appPath: String?
}

struct ProcessRanking: Sendable {
    let cpu: [ProcessReading]?  // Percentage of the machine. First sample has no interval.
    let ram: [ProcessReading]   // Physical footprint in bytes.
}

#if !APP_STORE
/// One instance per open dashboard. Only the preceding sample is retained.
struct ProcessSampler: Sendable {
    struct Sample: Sendable {
        let start, time, cpu, footprint: UInt64
    }

    private let processors: Int
    private let limits: ProcessLimits
    private var previous: [pid_t: Sample]?

    init(processors: Int = ProcessInfo.processInfo.activeProcessorCount, limits: ProcessLimits = ProcessLimits()) {
        self.processors = max(processors, 1)
        self.limits = limits
    }

    mutating func sample() -> ProcessRanking {
        var current: [pid_t: Sample] = [:]
        let count = proc_listallpids(nil, 0)
        if count > 0 {
            // Allow for processes created between the size query and the read.
            var pids = [pid_t](repeating: 0, count: Int(count) + 64)
            let filled = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
            current.reserveCapacity(pids.count)
            for pid in pids.prefix(Int(max(0, filled))) where pid > 0 {
                var info = rusage_info_v0()
                let result = withUnsafeMutablePointer(to: &info) {
                    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                        proc_pid_rusage(pid, RUSAGE_INFO_V0, $0)
                    }
                }
                // Skip inaccessible and exited processes. Do not mix RSS and footprint.
                guard result == 0, info.ri_proc_exit_abstime == 0 else { continue }
                current[pid] = Sample(start: info.ri_proc_start_abstime, time: mach_absolute_time(),
                                      cpu: info.ri_user_time + info.ri_system_time,
                                      footprint: info.ri_phys_footprint)
            }
        }
        return rank(current, describe: Self.describe)
    }

    mutating func rank(_ current: [pid_t: Sample], describe: (pid_t, Double) -> ProcessReading) -> ProcessRanking {
        func top(_ limit: Int, by metric: (pid_t, Sample) -> Double?) -> [ProcessReading] {
            var best: [(pid: pid_t, value: Double)] = []
            for (pid, sample) in current {
                guard let value = metric(pid, sample), value > 0 else { continue }
                let index = best.firstIndex {
                    value > $0.value || (value == $0.value && pid < $0.pid)
                } ?? best.count
                guard index < limit else { continue }
                best.insert((pid, value), at: index)
                if best.count > limit { best.removeLast() }
            }
            return best.map { describe($0.pid, $0.value) }
        }

        let cpu = previous.map { old in
            top(limits.cpu) { pid, sample in
                guard let before = old[pid], before.start == sample.start,
                      sample.time > before.time, sample.cpu >= before.cpu else { return nil }
                // The CPU counters and mach_absolute_time() use the same clock units.
                let elapsed = Double(sample.time - before.time)
                return min(100, 100 * Double(sample.cpu - before.cpu) / elapsed / Double(processors))
            }
        }
        previous = current
        return ProcessRanking(cpu: cpu, ram: top(limits.ram) { _, sample in Double(sample.footprint) })
    }

    // Only resolve visible rows. Helpers get their parent app's icon but remain separate processes.
    private static func describe(_ pid: pid_t, value: Double) -> ProcessReading {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 4 * Int(MAXPATHLEN)) { bytes in
            let size = proc_pidpath(pid, bytes.baseAddress, UInt32(bytes.count))
            if size > 0 {
                let path = String(decoding: bytes.prefix(Int(size)), as: UTF8.self)
                let bundle = path.range(of: ".app/Contents/").map { String(path[..<$0.lowerBound]) + ".app" }
                return ProcessReading(pid: pid, name: (path as NSString).lastPathComponent, value: value, appPath: bundle)
            }
            let length = proc_name(pid, bytes.baseAddress, UInt32(bytes.count))
            let name = length > 0 ? String(decoding: bytes.prefix(Int(length)), as: UTF8.self) : "PID \(pid)"
            return ProcessReading(pid: pid, name: name, value: value)
        }
    }
}
#endif
