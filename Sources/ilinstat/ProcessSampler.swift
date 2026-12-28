import Darwin
import Foundation

struct ProcessReading: Sendable {
    let pid: pid_t
    let name: String
    let value: Double
    var appPath: String?
    #if !APP_STORE
    var children: [ProcessReading] = []
    #endif
}

struct ProcessRanking: Sendable {
    let cpu: [ProcessReading]?  // Percentage of the machine. First sample has no interval.
    let ram: [ProcessReading]   // Physical footprint in bytes.
    #if !APP_STORE
    // Games and optional history always use the actual ungrouped leaders.
    var sampledAt = Date()
    var groupedCPU: [ProcessReading]?
    var groupedRAM: [ProcessReading]?
    var leadingCPU: ProcessReading? { cpu?.first }
    var leadingRAM: ProcessReading? { ram.first }
    #endif
}

#if !APP_STORE
/// A separate reader is used for sparse background samples when explicitly enabled.
actor ProcessReader {
    private var sampler: ProcessSampler

    init(limits: ProcessLimits, groupByApp: Bool) {
        sampler = ProcessSampler(limits: limits, groupByApp: groupByApp)
    }

    func sample() -> ProcessRanking? {
        guard !Task.isCancelled else { return nil }
        let reading = sampler.sample()
        return Task.isCancelled ? nil : reading
    }
}

/// Only the preceding sample is retained.
struct ProcessSampler: Sendable {
    struct Sample: Sendable {
        let start, time, cpu, footprint: UInt64
    }

    private let processors: Int
    private let limits: ProcessLimits
    private let groupByApp: Bool
    private var previous: [pid_t: Sample]?
    private var identities: [pid_t: (start: UInt64, binary: UUID, row: ProcessReading)] = [:]

    init(processors: Int = ProcessInfo.processInfo.activeProcessorCount, limits: ProcessLimits = ProcessLimits(),
         groupByApp: Bool = false) {
        self.processors = max(processors, 1)
        self.limits = limits
        self.groupByApp = groupByApp
    }

    mutating func sample() -> ProcessRanking {
        let sampledAt = Date()
        var current: [pid_t: Sample] = [:]
        var names: [pid_t: (start: UInt64, binary: UUID, row: ProcessReading)] = [:]
        let count = proc_listallpids(nil, 0)
        if count > 0 {
            // Allow for processes created between the size query and the read.
            var pids = [pid_t](repeating: 0, count: Int(count) + 64)
            let filled = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
            current.reserveCapacity(pids.count)
            if groupByApp { names.reserveCapacity(pids.count) }
            for pid in pids.prefix(Int(max(0, filled))) where pid > 0 {
                if current.count.isMultiple(of: 64), Task.isCancelled {
                    return ProcessRanking(cpu: nil, ram: [], sampledAt: sampledAt)
                }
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
                // Avoid a path lookup for every process every tick. PID recycling and
                // exec into a new image invalidate the entry, and exits disappear.
                if groupByApp {
                    let binary = UUID(uuid: info.ri_uuid)
                    if let known = identities[pid], known.start == info.ri_proc_start_abstime, known.binary == binary {
                        names[pid] = known
                    } else {
                        names[pid] = (info.ri_proc_start_abstime, binary, Self.describe(pid, value: 0))
                    }
                }
            }
        }
        identities = names
        var result = rank(current) { pid, value in
            names[pid]?.row ?? Self.describe(pid, value: value)
        }
        result.sampledAt = sampledAt
        return result
    }

    mutating func rank(_ current: [pid_t: Sample], describe: (pid_t, Double) -> ProcessReading) -> ProcessRanking {
        // Background and flat modes only resolve the surviving top-N names.
        func top(_ limit: Int, by metric: (pid_t, Sample) -> Double?) -> (raw: [ProcessReading], apps: [ProcessReading]?) {
            if groupByApp {
                var rows: [ProcessReading] = []
                for (pid, sample) in current {
                    guard let value = metric(pid, sample) else { continue }
                    let row = describe(pid, value)
                    guard value > 0 || row.appPath != nil else { continue }
                    rows.append(ProcessReading(pid: pid, name: row.name, value: value, appPath: row.appPath))
                }
                rows.sort(by: Self.ordered)
                return (rows.prefix(limit).filter { $0.value > 0 }, Self.grouped(rows, limit: limit))
            }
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
            return (best.map { describe($0.pid, $0.value) }, nil)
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
        let ram = top(limits.ram) { _, sample in Double(sample.footprint) }
        return ProcessRanking(cpu: cpu?.raw, ram: ram.raw, groupedCPU: cpu?.apps, groupedRAM: ram.apps)
    }

    private static func ordered(_ lhs: ProcessReading, _ rhs: ProcessReading) -> Bool {
        lhs.value == rhs.value ? lhs.pid < rhs.pid : lhs.value > rhs.value
    }

    // Group the full sorted sample by outer application path. Matching names
    // alone cannot tell two installations (or unrelated daemons) apart.
    private static func grouped(_ rows: [ProcessReading], limit: Int) -> [ProcessReading] {
        var apps: [String: [ProcessReading]] = [:]
        var results: [ProcessReading] = []
        for row in rows {
            if let path = row.appPath {
                apps[path, default: []].append(row)
            } else {
                results.append(row)
            }
        }
        for (path, members) in apps {
            guard let first = members.first, first.value > 0 else { continue }
            let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            let total = members.reduce(0.0) { $0 + $1.value }
            results.append(ProcessReading(pid: first.pid, name: name, value: total, appPath: path,
                                          children: members.count > 1 ? members : []))
        }
        results.sort(by: ordered)
        return Array(results.prefix(limit))
    }

    // Nested helpers share their outermost bundle.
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
