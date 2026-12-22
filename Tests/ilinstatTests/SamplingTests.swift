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
