import Foundation

enum UsageStyle: String, CaseIterable, Sendable {
    case percentage, ring, verticalBar, horizontalBar
    case catEyes, overtime, ink, moonPhase, petriDish, appleBite, officeWorker
}

struct PollIntervals: Equatable {
    static let choices = [1, 2, 3, 5, 10, 15, 30, 60]

    var cpu = 2
    var ram = 5
    var processes = 2
}

struct ProcessLimits: Equatable, Sendable {
    static let choices = Array(5...10)

    let cpu: Int
    let ram: Int

    init(cpu: Int = 5, ram: Int = 5) {
        self.cpu = Self.choices.contains(cpu) ? cpu : 5
        self.ram = Self.choices.contains(ram) ? ram : 5
    }
}

struct FontSelection: Equatable, Sendable {
    var latin: String?
    var cjk: String?
}

struct Preferences: Equatable {
    var language: AppLanguage = .system
    var fonts = FontSelection()
    var cpuStyle: UsageStyle = .percentage
    var ramStyle: UsageStyle = .percentage
    var thermalIcon = false
    var personality: ThermalPersonality = .standard
    var customThermal = ThermalLabels()
    var compactMenuBar = false
    var meterAccents = false
    var showCPU = true
    var showRAM = true
    var showThermal = true
    var onlyWhenNeeded = false
    var groupByApp = true
    #if !APP_STORE
    var recordProcessHistory = false
    #endif
    var intervals = PollIntervals()
    var processLimits = ProcessLimits()

    init() {}

    init(defaults: UserDefaults) {
        language = AppLanguage(rawValue: defaults.string(forKey: "language") ?? "") ?? .system
        fonts.latin = defaults.string(forKey: "latinFont")
        fonts.cjk = defaults.string(forKey: "cjkFont")
        cpuStyle = UsageStyle(rawValue: defaults.string(forKey: "cpuStyle") ?? "") ?? .percentage
        ramStyle = UsageStyle(rawValue: defaults.string(forKey: "ramStyle") ?? "") ?? .percentage
        thermalIcon = defaults.object(forKey: "thermalIcon") as? Bool ?? false
        personality = ThermalPersonality(rawValue: defaults.string(forKey: "personality") ?? "") ?? .standard
        customThermal = ThermalLabels((defaults.stringArray(forKey: "customThermal") ?? []).map(ThermalLabels.customWord))
        compactMenuBar = defaults.bool(forKey: "compactMenuBar")
        meterAccents = defaults.bool(forKey: "meterAccents")
        showCPU = defaults.object(forKey: "showCPU") as? Bool ?? true
        showRAM = defaults.object(forKey: "showRAM") as? Bool ?? true
        showThermal = defaults.object(forKey: "showThermal") as? Bool ?? true
        if !showCPU && !showRAM && !showThermal { showCPU = true }
        onlyWhenNeeded = (showCPU || showRAM) && defaults.bool(forKey: "onlyWhenNeeded")
        #if !APP_STORE
        groupByApp = defaults.object(forKey: "groupByApp") as? Bool ?? true
        recordProcessHistory = defaults.bool(forKey: "recordProcessHistory")
        #endif
        func seconds(_ key: String, fallback: Int) -> Int {
            let value = defaults.integer(forKey: key)
            return PollIntervals.choices.contains(value) ? value : fallback
        }
        intervals.cpu = seconds("cpuSeconds", fallback: intervals.cpu)
        intervals.ram = seconds("ramSeconds", fallback: intervals.ram)
        intervals.processes = seconds("processSeconds", fallback: intervals.processes)
        processLimits = ProcessLimits(cpu: defaults.integer(forKey: "cpuProcessLimit"),
                                      ram: defaults.integer(forKey: "ramProcessLimit"))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(language.rawValue, forKey: "language")
        defaults.set(fonts.latin, forKey: "latinFont")
        defaults.set(fonts.cjk, forKey: "cjkFont")
        defaults.set(cpuStyle.rawValue, forKey: "cpuStyle")
        defaults.set(ramStyle.rawValue, forKey: "ramStyle")
        defaults.set(thermalIcon, forKey: "thermalIcon")
        defaults.set(personality.rawValue, forKey: "personality")
        defaults.set(customThermal.values, forKey: "customThermal")
        defaults.set(compactMenuBar, forKey: "compactMenuBar")
        defaults.set(meterAccents, forKey: "meterAccents")
        defaults.set(showCPU, forKey: "showCPU")
        defaults.set(showRAM, forKey: "showRAM")
        defaults.set(showThermal, forKey: "showThermal")
        defaults.set(onlyWhenNeeded, forKey: "onlyWhenNeeded")
        #if !APP_STORE
        defaults.set(groupByApp, forKey: "groupByApp")
        defaults.set(recordProcessHistory, forKey: "recordProcessHistory")
        #endif
        defaults.set(intervals.cpu, forKey: "cpuSeconds")
        defaults.set(intervals.ram, forKey: "ramSeconds")
        defaults.set(intervals.processes, forKey: "processSeconds")
        defaults.set(processLimits.cpu, forKey: "cpuProcessLimit")
        defaults.set(processLimits.ram, forKey: "ramProcessLimit")
    }
}
