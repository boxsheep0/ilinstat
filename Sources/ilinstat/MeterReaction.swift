import Foundation

struct MeterReaction: OptionSet, Sendable {
    let rawValue: Int
    static let cpu = Self(rawValue: 1)
    static let ram = Self(rawValue: 2)
}

/// Borrow existing sample ticks for blinks. Only a reaction's final frame
/// needs a delayed redraw, regardless of how many meters are animated.
struct MeterMotion {
    private var nextBlink: DispatchTime

    init(now: DispatchTime = .now()) {
        nextBlink = now + .seconds(12)
    }

    mutating func sample(preferences: Preferences, oldCPU: Int?, cpu: Int?, oldRAM: Int?, ram: Int?,
                         reduceMotion: Bool, now: DispatchTime = .now()) -> MeterReaction {
        guard !reduceMotion else { return [] }
        let blink = now >= nextBlink && (preferences.cpuStyle == .catEyes || preferences.ramStyle == .catEyes)
        if blink { nextBlink = now + .seconds(Int.random(in: 12...22)) }
        func changed(_ style: UsageStyle, _ old: Int?, _ new: Int?) -> Bool {
            guard let old, let new else { return false }
            if style == .catEyes { return blink }
            return style == .officeWorker && PixelMeters.workerStage(old) != PixelMeters.workerStage(new)
        }
        var reaction: MeterReaction = []
        if changed(preferences.cpuStyle, oldCPU, cpu) { reaction.insert(.cpu) }
        if changed(preferences.ramStyle, oldRAM, ram) { reaction.insert(.ram) }
        return reaction
    }
}
