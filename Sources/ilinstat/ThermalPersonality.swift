import Foundation

struct ThermalLabels: Equatable, Sendable {
    static let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
    private(set) var values: [String]

    init(_ values: [String] = []) {
        self.values = Self.states.indices.map { values.indices.contains($0) ? values[$0] : "" }
    }

    // Limit complete characters, not UTF-16 units. Flags and ZWJ emoji count as one.
    static func customWord(_ input: String) -> String {
        String(input.prefix(10).map { $0.isNewline || $0 == "\t" ? " " : $0 })
    }

    subscript(_ state: ProcessInfo.ThermalState) -> String {
        get {
            guard let index = Self.states.firstIndex(of: state) else { return "?" }
            return values[index]
        }
        set {
            guard let index = Self.states.firstIndex(of: state) else { return }
            values[index] = newValue
        }
    }
}

enum ThermalPersonality: String, CaseIterable, Sendable {
    case standard, cat, fine, steak, afterDark, corporate, hongKong, meme, custom

    func title(in language: AppLanguage) -> String {
        switch self {
        case .standard: language.text("Standard", "標準", "标准")
        case .cat: language.text("Cat Mode", "貓語", "猫语")
        case .fine: language.text("Everything Is Fine", "嘴硬")
        case .steak: language.text("Steakhouse", "牛扒")
        case .afterDark: language.text("After Dark", "少兒不宜", "少儿不宜")
        case .corporate: language.text("Corporate Life", "打工仔")
        case .hongKong: language.text("Hong Kong Edition", "香港人")
        case .meme: language.text("This Is Fine", "網絡迷因", "网络迷因")
        case .custom: language.text("Custom", "自訂", "自定义")
        }
    }

    func labels(in language: AppLanguage, custom: ThermalLabels = ThermalLabels()) -> ThermalLabels {
        let words: [String] = switch self {
        case .standard:
            ThermalLabels.states.map(language.thermalLabel)
        case .cat:
            language.text(["Meow", "Meoow", "Meooow", "MEOWWW!"],
                          ["咪", "喵", "老吳", "內個"])
        case .fine:
            language.text(["Fine", "Fine.", "FINE.", "FIRE!"],
                          ["沒事", "真沒事", "我沒…", "救命！"],
                          ["没事", "真没事", "我没…", "救命！"])
        case .steak:
            language.text(["Rare", "Medium", "Well Done", "Charcoal"],
                          ["三成熟", "五成熟", "全熟", "炭"],
                          ["三分熟", "五分熟", "全熟", "炭"])
        case .afterDark:
            language.text(["Oh", "Ohh", "OHHH", "SAFEWORD!"],
                          ["嗯", "嗯嗯", "啊啊啊", "安全詞！"],
                          ["嗯", "嗯嗯", "啊啊啊", "安全词！"])
        case .corporate:
            language.text(["Idle", "Busy", "Burnout", "I QUIT"],
                          ["扮工", "開工", "OT", "唔撈啦！"],
                          ["摸魚中", "搬磚中", "996", "007！"])
        case .hongKong:
            ["hea緊", "忙緊", "頂唔緊", "屌！"]
        case .meme:
            language.text(["This", "Is", "Fine", "🔥"],
                          ["問題不大", "問題不小", "問題很大", "寄"],
                          ["问题不大", "问题不小", "问题很大", "寄"])
        case .custom:
            ThermalLabels.states.map { state in
                let word = custom[state].trimmingCharacters(in: .whitespacesAndNewlines)
                return word.isEmpty ? language.thermalLabel(state) : word
            }
        }
        return ThermalLabels(words)
    }
}
