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

@Test func historyAndForegroundSamplingLeaveMeterDeadlinesAlone() {
    let start = DispatchTime.now()
    var clock = SamplingSchedule(start: start, intervals: .init(cpu: 60, ram: 60, processes: 3))
    _ = clock.due(at: start)
    clock.startProcesses(at: start + .seconds(15), every: 15)
    #expect(clock.deadline == start + .seconds(15))
    let history = clock.due(at: start + .seconds(15))
    #expect(history.processes && !history.cpu && !history.ram)
    #expect(clock.deadline == start + .seconds(30))

    let opening = start + .milliseconds(16650)
    clock.startProcesses(at: opening, every: 3)
    #expect(!clock.due(at: start + .milliseconds(16649)).processes)
    #expect(clock.due(at: opening).processes)
    #expect(clock.deadline == opening + .seconds(3))
    let late = clock.due(at: opening + .seconds(22))
    #expect(late.processes && !late.cpu && !late.ram)
    #expect(clock.deadline == opening + .seconds(24))
    clock.stopProcesses()
    #expect(clock.deadline == start + .seconds(60))
    let readings = clock.due(at: clock.deadline)
    #expect(readings.cpu && readings.ram && !readings.processes)
}
