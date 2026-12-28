import Foundation

enum MenuPreset: CaseIterable {
    case classic, minimal, hongKong

    func title(in language: AppLanguage) -> String {
        switch self {
        case .classic: language.text("Classic", "經典", "经典")
        case .minimal: language.text("Minimal", "極簡", "极简")
        case .hongKong: language.text("Hong Kong", "香港")
        }
    }

    func applying(to current: Preferences) -> Preferences {
        var result = current
        result.showCPU = true
        result.showRAM = true
        result.showThermal = true
        result.onlyWhenNeeded = false
        result.compactMenuBar = self != .classic
        result.thermalIcon = self == .minimal
        result.personality = self == .hongKong ? .hongKong : .standard
        switch self {
        case .classic: (result.cpuStyle, result.ramStyle) = (.percentage, .percentage)
        case .minimal: (result.cpuStyle, result.ramStyle) = (.ring, .verticalBar)
        case .hongKong: (result.cpuStyle, result.ramStyle) = (.officeWorker, .overtime)
        }
        return result
    }
}

enum PresetWelcome {
    private static let pending = "menuPresetPending"

    // Evaluate before Sparkle starts. A first launch isn't necessarily a first panel open.
    static func shouldOffer(in defaults: UserDefaults) -> Bool {
        if let value = defaults.object(forKey: pending) as? Bool { return value }
        let previousKeys = ["language", "cpuStyle", "ramStyle", "thermalIcon", "personality",
                            "customThermal", "latinFont", "cjkFont", "compactMenuBar", "meterAccents",
                            "cpuSeconds", "ramSeconds", "processSeconds", "cpuProcessLimit", "ramProcessLimit",
                            "cupStreak", "cupBest", "SUHasLaunchedBefore", "lastSuccessfulUpdateCheck"]
        let isNew = !previousKeys.contains { defaults.object(forKey: $0) != nil }
        defaults.set(isNew, forKey: pending)
        return isNew
    }

    static func dismiss(in defaults: UserDefaults) {
        defaults.set(false, forKey: pending)
    }
}

/// No timer of its own. Only two real readings on the same side can confirm a transition.
struct MenuDemand {
    static let high = 80
    static let low = 60
    private var since: DispatchTime?
    private(set) var expanded = false

    @discardableResult
    mutating func observe(cpu: Int?, at now: DispatchTime = .now()) -> Bool {
        guard let cpu, expanded ? cpu <= Self.low : cpu >= Self.high else {
            since = nil
            return false
        }
        guard let start = since, now >= start else {
            since = now
            return false
        }
        guard now >= start + .seconds(expanded ? 15 : 10) else { return false }
        expanded.toggle()
        since = nil
        return true
    }
}
