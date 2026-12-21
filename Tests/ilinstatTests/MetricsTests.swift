import Darwin
import Foundation
import Testing
@testable import ilinstat

@Test func aggregateCPU() {
    let start = Ticks(user: 100, system: 8, idle: 100, nice: 1)
    #expect(start.usage(since: start) == nil)
    #expect(Ticks(user: 100, system: 8, idle: 190, nice: 1).usage(since: start) == 0)
    #expect(Ticks(user: 101, system: 8, idle: 100, nice: 1).usage(since: start) == 100)
    #expect(Ticks(user: 111, system: 11, idle: 160, nice: 2).usage(since: start) == 20)
}

@Test func counterWrap() {
    let start = Ticks(user: .max, system: 0, idle: 5, nice: 0)
    #expect(Ticks(user: 0, system: 0, idle: 7, nice: 0).usage(since: start) == 33)
}

@Test func physicalMemory() {
    var vm = vm_statistics64_data_t()
    vm.internal_page_count = 60
    vm.purgeable_count = 10
    vm.wire_count = 12
    vm.compressor_page_count = 6
    vm.external_page_count = 25
    vm.total_uncompressed_pages_in_compressor = 50
    #expect(Metrics.memoryUsage(vm, totalPages: 100) == 68)
    #expect(Metrics.memoryUsage(vm, totalPages: 0) == nil)
    #expect(Metrics.memoryUsage(vm, totalPages: 60) == 100)
    vm.purgeable_count = 61
    #expect(Metrics.memoryUsage(vm, totalPages: 100) == 18)
}

@Test func thermalLabels() {
    let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
    #expect(states.map(\.label) == ["正常", "微熱", "高熱", "過熱"])
}

@Test func liveReadingsAndReset() async throws {
    let metrics = Metrics()
    #expect(metrics.cpu() == nil)
    let ram = try #require(metrics.ram())
    try await Task.sleep(for: .milliseconds(350))
    let cpu = try #require(metrics.cpu())
    print("Live sample: CPU \(cpu)%, RAM \(ram)%, \(ProcessInfo.processInfo.thermalState.label)")
    #expect((0...100).contains(cpu) && (1...100).contains(ram))
    metrics.reset()
    #expect(metrics.cpu() == nil)
}
