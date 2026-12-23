import Foundation
import Testing
@testable import ilinstat

private let thermalStates: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]

@Test func personalityPhrasesMatchEachThermalState() {
    // The Cantonese and mixed-script phrases are intentional, including in Simplified Chinese.
    let cantonese = ["hea緊", "忙緊", "頂唔緊", "屌！"]
    let cat = ["咪", "喵", "老吳", "內個"]
    let phrases: [(ThermalPersonality, [String], [String], [String])] = [
        (.cat, ["Meow", "Meoow", "Meooow", "MEOWWW!"], cat, cat),
        (.fine, ["Fine", "Fine.", "FINE.", "FIRE!"],
         ["沒事", "真沒事", "我沒…", "救命！"], ["没事", "真没事", "我没…", "救命！"]),
        (.steak, ["Rare", "Medium", "Well Done", "Charcoal"],
         ["三成熟", "五成熟", "全熟", "炭"], ["三分熟", "五分熟", "全熟", "炭"]),
        (.afterDark, ["Oh", "Ohh", "OHHH", "SAFEWORD!"],
         ["嗯", "嗯嗯", "啊啊啊", "安全詞！"], ["嗯", "嗯嗯", "啊啊啊", "安全词！"]),
        (.corporate, ["Idle", "Busy", "Burnout", "I QUIT"],
         ["扮工", "開工", "OT", "唔撈啦！"], ["摸魚中", "搬磚中", "996", "007！"]),
        (.hongKong, cantonese, cantonese, cantonese),
        (.meme, ["This", "Is", "Fine", "🔥"],
         ["問題不大", "問題不小", "問題很大", "寄"], ["问题不大", "问题不小", "问题很大", "寄"])
    ]
    for (personality, english, traditional, simplified) in phrases {
        let translations: [(AppLanguage, [String])] = [
            (.english, english), (.traditional, traditional), (.simplified, simplified)
        ]
        for (language, expected) in translations {
            let labels = personality.labels(in: language)
            #expect(thermalStates.map { labels[$0] } == expected, "\(personality) in \(language)")
        }
    }
}

@Test func personalityPickerNames() {
    let presets: [ThermalPersonality] = [.cat, .fine, .steak, .afterDark, .corporate, .hongKong, .meme, .custom]
    #expect(presets.map { $0.title(in: .english) } == [
        "Cat Mode", "Everything Is Fine", "Steakhouse", "After Dark",
        "Corporate Life", "Hong Kong Edition", "This Is Fine", "Custom"
    ])
    #expect(presets.map { $0.title(in: .traditional) } == [
        "貓語", "嘴硬", "牛扒", "少兒不宜", "打工仔", "香港人", "網絡迷因", "自訂"
    ])
    for language in AppLanguage.allCases {
        let names = ThermalPersonality.allCases.map { $0.title(in: language) }
        #expect(Set(names).count == names.count)
        #expect(!names.contains(""))
    }
}

@Test func customThermalFallbackIsLocalToEachState() {
    let words = ["🧑🏽‍🍳", "Warm up", "散熱", "🏳️‍🌈"]
    for language in AppLanguage.allCases where language != .system {
        let standard = thermalStates.map(language.thermalLabel)
        #expect(ThermalPersonality.standard.labels(in: language, custom: ThermalLabels(words)).values == standard)
        #expect(ThermalPersonality.custom.labels(in: language).values == standard)
        for (index, state) in thermalStates.enumerated() {
            var custom = ThermalLabels(words)
            custom[state] = " \t　\n"
            var expected = words
            expected[index] = standard[index]
            #expect(ThermalPersonality.custom.labels(in: language, custom: custom).values == expected)
        }
    }
}

@Test func personalityPreferencesPreserveIconsAndCustomWords() throws {
    let name = "ilinstatTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(true, forKey: "thermalIcon")
    var model = Preferences(defaults: defaults)
    #expect(model.personality == .standard)
    #expect(model.thermalIcon)
    #expect(model.customThermal.values == ["", "", "", ""])
    model.customThermal = ThermalLabels(["👩🏻‍💻", "", "頂唔緊", "🔥"])
    for mode in ThermalPersonality.allCases {
        model.personality = mode
        model.save(to: defaults)
        let reopened = try #require(UserDefaults(suiteName: name))
        #expect(Preferences(defaults: reopened) == model)
    }
    defaults.set("not-a-mode", forKey: "personality")
    let corrected = Preferences(defaults: defaults)
    #expect(corrected.personality == .standard)
    #expect(corrected.thermalIcon)
    #expect(corrected.customThermal == model.customThermal)
}
