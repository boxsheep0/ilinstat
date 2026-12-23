import Foundation
import Testing
@testable import ilinstat

@Test func systemLanguageOrder() {
    #expect(AppLanguage.system.resolved(preferred: ["fr-FR", "zh-HK", "en-US"]) == .traditional)
    #expect(AppLanguage.system.resolved(preferred: ["en-GB", "zh-TW"]) == .english)
    #expect(AppLanguage.system.resolved(preferred: ["ja-JP", "fr-CA"]) == .english)
    #expect(AppLanguage.system.resolved(preferred: []) == .english)
    for choice in AppLanguage.allCases where choice != .system {
        #expect(choice.resolved(preferred: ["zh-CN", "en-US"]) == choice)
    }
}

@Test func chineseWritingSystems() {
    for identifier in ["zh-TW", "zh-HK", "zh-MO", "zh-Hant", "zh-Hant-CN", "zh_Hant_SG"] {
        #expect(AppLanguage.system.resolved(preferred: [identifier]) == .traditional)
    }
    for identifier in ["zh", "zh-CN", "zh-SG", "zh-Hans", "zh-Hans-MO", "zh_Hans_TW"] {
        #expect(AppLanguage.system.resolved(preferred: [identifier]) == .simplified)
    }
}

@Test func translatedReadingsAndControls() {
    let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
    #expect(states.map(AppLanguage.english.thermalLabel) == ["Normal", "Warm", "Hot", "Critical"])
    #expect(states.map(AppLanguage.traditional.thermalLabel) == ["正常", "微熱", "高熱", "過熱"])
    #expect(states.map(AppLanguage.simplified.thermalLabel) == ["正常", "微热", "高热", "过热"])
    #expect(AppLanguage.english.seconds(1) == "1 second")
    #expect(AppLanguage.english.seconds(5) == "5 seconds")
    #expect(AppLanguage.traditional.seconds(5) == "5 秒")
    #expect(AppLanguage.simplified.seconds(5) == "5 秒")
    for language in AppLanguage.allCases {
        #expect(language.cpuLabels.count == 3)
        #expect(language.ramLabels.count == 3)
        #expect(language.name(of: .system) == language.followSystem)
        #expect(language.name(of: .english) == "English")
        #expect(language.name(of: .traditional) == "繁體中文")
        #expect(language.name(of: .simplified) == "简体中文")
    }
}
