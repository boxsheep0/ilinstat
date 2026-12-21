import Darwin
import Foundation

struct Ticks {
    let user, system, idle, nice: UInt32

    func usage(since old: Ticks) -> Int? {
        // Each cumulative Mach counter can wrap independently.
        let busy = UInt64(user &- old.user) + UInt64(system &- old.system) + UInt64(nice &- old.nice)
        let total = busy + UInt64(idle &- old.idle)
        guard total > 0 else { return nil }
        return Int((100 * busy + total / 2) / total)
    }
}

final class Metrics {
    private let host = mach_host_self()
    private let totalPages = ProcessInfo.processInfo.physicalMemory / UInt64(getpagesize())
    private var previous: Ticks?

    deinit { mach_port_deallocate(mach_task_self_, host) }

    func reset() { previous = nil }

    func cpu() -> Int? {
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

    func ram() -> Int? {
        var vm = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Self.memoryUsage(vm, totalPages: totalPages)
    }

    static func memoryUsage(_ vm: vm_statistics64_data_t, totalPages: UInt64) -> Int? {
        guard totalPages > 0 else { return nil }
        // Exclude file cache and reclaimable pages. Count actual compressor storage.
        let anonymous = vm.internal_page_count - min(vm.purgeable_count, vm.internal_page_count)
        let used = UInt64(anonymous) + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)
        return Int(min(100, (100 * used + totalPages / 2) / totalPages))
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
