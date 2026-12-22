import Darwin
import Foundation

struct CPUUsage: Equatable {
    let user, system, idle: UInt64
    var total: UInt64 { user + system + idle }
    var percent: Int { Int((100 * (user + system) + total / 2) / total) }
}

struct MemoryUsage: Equatable {
    // Byte counts, including the actual space taken by the compressor.
    let app, wired, compressed, total: UInt64
    var used: UInt64 { min(app + wired + compressed, total) }
    var percent: Int { Int((100 * used + total / 2) / total) }
}

struct Ticks {
    let user, system, idle, nice: UInt32

    func usage(since old: Ticks) -> CPUUsage? {
        // Each cumulative Mach counter can wrap independently.
        let result = CPUUsage(user: UInt64(user &- old.user) + UInt64(nice &- old.nice),
                              system: UInt64(system &- old.system), idle: UInt64(idle &- old.idle))
        return result.total > 0 ? result : nil
    }
}

final class Metrics {
    private let host = mach_host_self()
    private let physicalMemory = ProcessInfo.processInfo.physicalMemory
    private var previous: Ticks?

    deinit { mach_port_deallocate(mach_task_self_, host) }

    func reset() { previous = nil }

    func cpu() -> CPUUsage? {
        var load = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: load) / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, count >= 4 else {
            reset()
            return nil
        }
        let (user, system, idle, nice) = load.cpu_ticks
        let now = Ticks(user: user, system: system, idle: idle, nice: nice)
        defer { previous = now }
        return previous.flatMap { now.usage(since: $0) }
    }

    func ram() -> MemoryUsage? {
        var vm = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Self.memoryUsage(vm, total: physicalMemory, pageSize: UInt64(getpagesize()))
    }

    static func memoryUsage(_ vm: vm_statistics64_data_t, total: UInt64, pageSize: UInt64) -> MemoryUsage? {
        guard total > 0, pageSize > 0 else { return nil }
        // Exclude file cache and reclaimable pages. Count actual compressor storage.
        let anonymous = vm.internal_page_count - min(vm.purgeable_count, vm.internal_page_count)
        return MemoryUsage(app: UInt64(anonymous) * pageSize, wired: UInt64(vm.wire_count) * pageSize,
                           compressed: UInt64(vm.compressor_page_count) * pageSize, total: total)
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: "正常"
        case .fair: "微熱"
        case .serious: "高熱"
        case .critical: "過熱"
        @unknown default: "未知"
        }
    }
}
