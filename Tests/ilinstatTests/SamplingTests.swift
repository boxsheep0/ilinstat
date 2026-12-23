import Dispatch
import Testing
@testable import ilinstat

@Test func independentSampling() {
    let start = DispatchTime.now()
    var schedule = SamplingSchedule(start: start)
    let first = schedule.due(at: start)
    #expect(first.cpu && first.ram)

    var cpu: [Int] = [], ram: [Int] = []
    for second in [2, 4, 5, 6, 8, 10] {
        #expect(schedule.deadline == start + .seconds(second))
        let due = schedule.due(at: schedule.deadline)
        if due.cpu { cpu.append(second) }
        if due.ram { ram.append(second) }
    }
    #expect(cpu == [2, 4, 6, 8, 10])
    #expect(ram == [5, 10])
    #expect(schedule.deadline == start + .seconds(12))
}

@Test func lateWakeupsSkipMissedSamples() {
    let start = DispatchTime.now()
    var schedule = SamplingSchedule(start: start)
    _ = schedule.due(at: start)
    let early = schedule.due(at: start + .milliseconds(1999))
    #expect(!early.cpu && !early.ram)
    let late = schedule.due(at: start + .milliseconds(13900))
    #expect(late.cpu && late.ram)
    #expect(schedule.deadline == start + .seconds(14))
    let next = schedule.due(at: start + .milliseconds(14100))
    #expect(next.cpu && !next.ram)
    #expect(schedule.deadline == start + .seconds(15))
}

@Test func dashboardWarmupHandlesEarlyTimer() {
    let start = DispatchTime.now() + .milliseconds(650)
    var schedule = SamplingSchedule(start: start)
    let early = schedule.due(at: start - .milliseconds(1))
    #expect(!early.cpu && !early.ram)
    #expect(schedule.deadline == start)
    let first = schedule.due(at: start)
    #expect(first.cpu && first.ram)
    #expect(schedule.deadline == start + .seconds(2))
}

@Test func distinctPollingIntervals() {
    let start = DispatchTime.now()
    let intervals = PollIntervals(cpu: 5, ram: 10, processes: 2)
    var clock = SamplingSchedule(start: start, intervals: intervals, includeProcesses: true)
    var dates: [Int] = []
    var cpu: [Int] = [], memory: [Int] = [], processes: [Int] = []
    for i in 0...10 {
        if clock.deadline == start + .seconds(i) { dates.append(i) }
        let due = clock.due(at: start + .seconds(i))
        if due.cpu { cpu.append(i) }
        if due.ram { memory.append(i) }
        if due.processes { processes.append(i) }
    }
    #expect(dates == [0, 2, 4, 5, 6, 8, 10])
    #expect(cpu == [0, 5, 10])
    #expect(memory == [0, 10])
    #expect(processes == [0, 2, 4, 6, 8, 10])
    clock.stopProcesses()
    #expect(clock.deadline == start + .seconds(15))
    let closed = clock.due(at: start + .seconds(20))
    #expect(closed.cpu && closed.ram && !closed.processes)
}

@Test func firstCPUCounterRetryIsBounded() {
    let start = DispatchTime.now()
    var clock = SamplingSchedule(start: start, intervals: .init(cpu: 60, ram: 30, processes: 1))
    let first = clock.due(at: start)
    #expect(first.cpu && first.ram && !first.processes)
    #expect(clock.deadline == start + .seconds(30))
    clock.retryFirstCPU(at: start)
    #expect(clock.deadline == start + .seconds(1))
    let second = clock.due(at: clock.deadline)
    #expect(second.cpu && !second.ram && !second.processes)
    clock.retryFirstCPU(at: start + .seconds(1))
    #expect(clock.deadline == start + .seconds(30))
}
