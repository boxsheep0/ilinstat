import Darwin
import Testing
@testable import ilinstat

private func reading(_ pid: pid_t, value: Double) -> ProcessReading {
    ProcessReading(pid: pid, name: String(pid), value: value)
}

@Test func independentTopFiveRankings() throws {
    var sampler = ProcessSampler(processors: 4)
    var first: [pid_t: ProcessSampler.Sample] = [:]
    var second: [pid_t: ProcessSampler.Sample] = [:]
    for pid: pid_t in 1...10 {
        let n = UInt64(pid)
        first[pid] = .init(start: 80, time: 100, cpu: 5, footprint: n * 10)
        second[pid] = .init(start: 80, time: 200, cpu: 5 + n * 10, footprint: (11 - n) * 10)
    }
    let initial = sampler.rank(first, describe: reading)
    #expect(initial.cpu == nil)
    #expect(initial.ram.map(\.pid) == [10, 9, 8, 7, 6])

    let result = sampler.rank(second, describe: reading)
    let cpu = try #require(result.cpu)
    #expect(cpu.map(\.pid) == [10, 9, 8, 7, 6])
    #expect(cpu.map(\.value) == [25, 22.5, 20, 17.5, 15])
    #expect(result.ram.map(\.name) == ["1", "2", "3", "4", "5"])
    #expect(result.ram.map(\.value) == [100, 90, 80, 70, 60])
}

@Test func configurableRankingLimits() {
    var first: [pid_t: ProcessSampler.Sample] = [:]
    var second: [pid_t: ProcessSampler.Sample] = [:]
    let pids: [pid_t] = Array(1...12)
    for pid in pids {
        first[pid] = .init(start: 1, time: 100, cpu: 1, footprint: UInt64(pid))
        second[pid] = .init(start: 1, time: 200, cpu: 1 + UInt64(pid), footprint: UInt64(13 - pid))
    }
    for cpu in 5...10 {
        for ram in 5...10 {
            var sampler = ProcessSampler(processors: 1, limits: ProcessLimits(cpu: cpu, ram: ram))
            let warmup = sampler.rank(first, describe: reading)
            #expect(warmup.cpu == nil)
            #expect(warmup.ram.map(\.pid) == Array(pids.reversed().prefix(ram)))
            var lookups = 0
            let ranked = sampler.rank(second) { pid, value in
                lookups += 1
                return reading(pid, value: value)
            }
            #expect(ranked.cpu?.map(\.pid) == Array(pids.reversed().prefix(cpu)))
            #expect(ranked.ram.map(\.pid) == Array(pids.prefix(ram)))
            #expect(lookups == cpu + ram)
        }
    }
}

@Test func processIdentityAndCounterDiscontinuities() throws {
    var sampler = ProcessSampler(processors: 1)
    let old = ProcessSampler.Sample(start: 1, time: 100, cpu: 20, footprint: 0)
    _ = sampler.rank([1: old, 2: old, 3: old, 4: old, 5: old, 6: old], describe: reading)
    let result = sampler.rank([
        1: .init(start: 101, time: 200, cpu: 100, footprint: 10),  // Reused PID
        2: .init(start: 1, time: 200, cpu: 10, footprint: 5),      // Counter reset
        3: .init(start: 1, time: 100, cpu: 30, footprint: 5),      // No elapsed time
        4: .init(start: 1, time: 200, cpu: 170, footprint: 0),     // Cap at 100%
        6: .init(start: 1, time: 140, cpu: 40, footprint: 0),
        7: .init(start: 120, time: 200, cpu: 60, footprint: 15)    // New process
    ], describe: reading)
    let cpu = try #require(result.cpu)
    #expect(cpu.map(\.pid) == [4, 6])
    #expect(cpu.map(\.value) == [100, 50])
    #expect(result.ram.map(\.pid) == [7, 1, 2, 3])
}

@Test func liveProcessRankings() async throws {
    var sampler = ProcessSampler()
    let initial = sampler.sample()
    #expect(initial.cpu == nil)
    #expect(!initial.ram.isEmpty)
    try await Task.sleep(for: .milliseconds(300))
    let result = sampler.sample()
    let cpu = try #require(result.cpu)
    #expect(cpu.allSatisfy { $0.value > 0 && $0.value <= 100 })
    for rows in [cpu, result.ram] {
        #expect(rows.count <= 5)
        #expect(Set(rows.map(\.pid)).count == rows.count)
        #expect(rows.allSatisfy { !$0.name.isEmpty && $0.value > 0 })
        #expect(rows.map(\.value) == rows.map(\.value).sorted(by: >))
    }
}
