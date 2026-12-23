import AppKit
import Testing
@testable import ilinstat

@Test func meterMotionIsBoundedAndRespectsAccessibility() {
    let start = DispatchTime.now()
    var motion = MeterMotion(now: start)
    var prefs = Preferences()
    prefs.cpuStyle = .catEyes
    prefs.ramStyle = .catEyes
    func sample(_ seconds: Int, _ from: Int? = 48, _ to: Int? = 48, reduced: Bool = false) -> MeterReaction {
        motion.sample(preferences: prefs, oldCPU: from, cpu: to, oldRAM: from, ram: to,
                      reduceMotion: reduced, now: start + .seconds(seconds))
    }
    #expect(sample(11).isEmpty)
    #expect(sample(12) == [.cpu, .ram])
    #expect(sample(20).isEmpty)
    #expect(sample(45, reduced: true).isEmpty)
    prefs.cpuStyle = .officeWorker
    #expect(sample(46, 48, 60) == .ram)
    #expect(sample(47, nil, 100).isEmpty)
    #expect(sample(48, 95, 96) == .cpu)
    #expect(sample(49, 99, 100).isEmpty)
    #expect(sample(50, 100, 12, reduced: true).isEmpty)
    prefs.ramStyle = .officeWorker
    #expect(sample(51, 21, 20) == [.cpu, .ram])
    prefs.cpuStyle = .ring
    prefs.ramStyle = .petriDish
    #expect(sample(90, 5, 99).isEmpty)
}

@MainActor
@Test func graphicalStylesPersistIndependently() throws {
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    var prefs = Preferences()
    for cpu in UsageStyle.allCases {
        for ram in UsageStyle.allCases {
            prefs.cpuStyle = cpu
            prefs.ramStyle = ram
            prefs.meterAccents = cpu != ram
            prefs.save(to: defaults)
            #expect(Preferences(defaults: defaults) == prefs)
        }
    }
}
