import AppKit
import Testing
@testable import ilinstat

@Test func menuBarReadings() {
    let translations: [(AppLanguage, String)] = [(.english, "Warm"), (.traditional, "微熱"), (.simplified, "微热")]
    for (language, warm) in translations {
        for compact in [false, true] {
            let format = MenuBarFormat(language: language, compact: compact)
            func reading(_ cpu: Int?, _ ram: Int?) -> String {
                format.title(cpu: cpu, ram: ram, thermal: .fair)
                    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }
            #expect(reading(12, 68) == (compact ? "12% 68% \(warm)" : "CPU 12% RAM 68% \(warm)"))
            #expect(reading(nil, 0) == (compact ? "–% 0% \(warm)" : "CPU –% RAM 0% \(warm)"))
            #expect(reading(100, nil) == (compact ? "100% –% \(warm)" : "CPU 100% RAM –% \(warm)"))
        }
    }
}

@MainActor
@Test func menuBarWidthFitsAllThermalStates() {
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
    for language in [AppLanguage.english, .traditional, .simplified] {
        let normal = MenuBarFormat(language: language, compact: false)
        let compact = MenuBarFormat(language: language, compact: true)
        #expect(compact.width(font: font) < normal.width(font: font))
        for format in [normal, compact] {
            let width = format.width(font: font)
            for state in states {
                let title = format.title(cpu: 100, ram: 100, thermal: state) as NSString
                #expect(title.size(withAttributes: [.font: font]).width <= width)
            }
        }
    }
}
