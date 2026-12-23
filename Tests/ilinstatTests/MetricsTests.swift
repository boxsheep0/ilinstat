import Darwin
import Foundation
import Testing
@testable import ilinstat

@Test func aggregateCPU() {
    let start = Ticks(user: 100, system: 8, idle: 100, nice: 1)
    #expect(start.usage(since: start) == nil)
    #expect(Ticks(user: 100, system: 8, idle: 190, nice: 1).usage(since: start)?.percent == 0)
    #expect(Ticks(user: 101, system: 8, idle: 100, nice: 1).usage(since: start)?.percent == 100)
    let usage = Ticks(user: 111, system: 11, idle: 160, nice: 2).usage(since: start)
    #expect(usage == CPUUsage(user: 12, system: 3, idle: 60))
    #expect(usage?.percent == 20)
}

@Test func counterWrap() {
    let start = Ticks(user: .max, system: 0, idle: 5, nice: 0)
    #expect(Ticks(user: 0, system: 0, idle: 7, nice: 0).usage(since: start)?.percent == 33)
}

@Test func physicalMemory() {
    var vm = vm_statistics64_data_t()
    vm.internal_page_count = 60
    vm.purgeable_count = 10
    vm.wire_count = 12
    vm.compressor_page_count = 6
    vm.external_page_count = 25
    vm.total_uncompressed_pages_in_compressor = 50
    let page: UInt64 = 16384
    let usage = Metrics.memoryUsage(vm, total: page * 100, pageSize: page)
    #expect(usage == MemoryUsage(app: 50 * page, wired: 12 * page, compressed: 6 * page, total: 100 * page))
    #expect(usage?.percent == 68)
    #expect(Metrics.memoryUsage(vm, total: 0, pageSize: page) == nil)
    #expect(Metrics.memoryUsage(vm, total: 60 * page, pageSize: page)?.percent == 100)
    vm.purgeable_count = 61
    #expect(Metrics.memoryUsage(vm, total: 100 * page, pageSize: page)?.percent == 18)
}

@Test func liveReadingsAndReset() async throws {
    let metrics = Metrics()
    #expect(metrics.cpu() == nil)
    let ram = try #require(metrics.ram()).percent
    // Mach may return the same cached counters to consecutive callers.
    var reading: CPUUsage?
    for _ in 0..<10 {
        try await Task.sleep(for: .milliseconds(200))
        reading = metrics.cpu()
        if reading != nil { break }
    }
    let cpu = try #require(reading).percent
    print("Live sample: CPU \(cpu)%, RAM \(ram)%, \(AppLanguage.english.thermalLabel(ProcessInfo.processInfo.thermalState))")
    #expect((0...100).contains(cpu) && (1...100).contains(ram))
    metrics.reset()
    #expect(metrics.cpu() == nil)
}
