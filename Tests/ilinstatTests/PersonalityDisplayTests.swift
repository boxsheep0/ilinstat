import AppKit
import Testing
@testable import ilinstat

private let custom = ThermalLabels(["👩🏻‍💻", "☀️", "熱辣辣", String(repeating: "🔥", count: 10)])

@MainActor
@Test func personalityMenuFitsEveryDisplayStyle() {
    let fonts = ReadingFonts()
    let font = fonts.menuLatin
    var prefs = Preferences()
    for cpu in UsageStyle.allCases {
        for ram in UsageStyle.allCases {
            prefs.cpuStyle = cpu
            prefs.ramStyle = ram
            for compact in [false, true] {
                prefs.compactMenuBar = compact
                let meters = MenuBarGraphics(preferences: prefs, font: font)
                for mode in ThermalPersonality.allCases {
                    let labels = mode.labels(in: .english, custom: custom)
                    let format = MenuBarFormat(language: .english, compact: compact, labels: labels)
                    for state in ThermalLabels.states {
                        let title = format.title(cpu: 100, ram: 100, thermal: state, graphics: meters)
                        #expect(title.hasSuffix(labels[state]))
                        if meters != nil { #expect(title == labels[state]) }
                        let styled = format.attributedTitle(cpu: 100, ram: 100, thermal: state,
                                                            graphics: meters, fonts: fonts)
                        let image = meters?.image(cpu: 100, ram: 100, thermal: state)
                        let gap = meters?.nativeGap ?? 0
                        let width = MenuBarFormat.width(image: image, title: styled, nativeGap: gap)
                        let available = width - (image?.size.width ?? 0) - gap - 12
                        #expect(available == ceil(styled.size().width))
                    }
                }
            }
        }
    }
    prefs.thermalIcon = true
    let meters = MenuBarGraphics(preferences: prefs, font: font)
    let format = MenuBarFormat(language: .english, compact: false, labels: custom)
    #expect(format.title(cpu: 100, ram: 100, thermal: .fair, graphics: meters).isEmpty)
}

@MainActor
@Test func personalityDashboardKeepsTruthAndFits() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        for mode in ThermalPersonality.allCases {
            let labels = mode.labels(in: language, custom: custom)
            let view = DashboardView(options: NSMenu(), language: language, thermal: .nominal, labels: labels) {}
            let text = try #require(view.subviews.first { $0.identifier?.rawValue == "thermalState" } as? NSTextField)
            let icon = try #require(view.subviews.compactMap { $0 as? NSImageView }.first)
            let actions = view.subviews.compactMap { $0 as? NSButton }
            #expect(actions.count == 4)
            #expect(actions.contains { $0.toolTip == language.playground })
            #expect(actions.allSatisfy { $0.frame.minX > text.frame.maxX })
            for state in ThermalLabels.states {
                view.update(thermal: state)
                let actual = language.thermalLabel(state)
                #expect(text.stringValue == labels[state])
                #expect(text.intrinsicContentSize.width <= text.frame.width)
                #expect(text.toolTip?.contains(actual) == true)
                #expect(icon.toolTip == text.toolTip)
                #expect(text.accessibilityLabel()?.contains(actual) == true)
                #expect(text.accessibilityValue() == actual)
            }
        }
    }
}

@MainActor
@Test func personalitySettingsPreviewAndEditing() throws {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.language = .english
    let view = SettingsView(preferences: prefs) { prefs = $0 }
    let pickers = view.subviews.compactMap { $0 as? NSPopUpButton }
    let picker = try #require(pickers.first { $0.identifier?.rawValue == "personality" })
    let language = try #require(pickers.first { $0.identifier?.rawValue == "language" })
    let fields = view.subviews.compactMap { $0 as? NSTextField }.filter {
        $0.identifier?.rawValue.hasPrefix("thermalWord") == true
    }
    #expect(fields.count == 4)
    func choose(_ control: NSPopUpButton, _ title: String) {
        control.selectItem(withTitle: title)
        _ = control.sendAction(control.action, to: control.target)
    }
    for mode in ThermalPersonality.allCases {
        choose(picker, mode.title(in: .english))
        #expect(prefs.personality == mode)
        #expect(fields.allSatisfy { $0.isEditable == (mode == .custom) })
        if mode != .custom {
            #expect(fields.map(\.stringValue) == mode.labels(in: .english).values)
            #expect(fields.allSatisfy { $0.intrinsicContentSize.width <= $0.frame.width })
        }
    }
    for (field, word) in zip(fields, custom.values) {
        field.stringValue = word
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
    }
    #expect(prefs.customThermal == custom)
    choose(language, "繁體中文")
    #expect(picker.titleOfSelectedItem == "自訂")
    #expect(fields.map(\.stringValue) == custom.values)
    choose(picker, "貓語")
    #expect(fields.map(\.stringValue) == ["咪", "喵", "老吳", "內個"])
    choose(picker, "自訂")
    #expect(fields.map(\.stringValue) == custom.values)
    #expect(fields.map(\.placeholderString) == ["正常", "微熱", "高熱", "過熱"])
}

@Test func customWordKeepsWholeEmojiOnOneLine() {
    let ten = String(repeating: "🧑🏽‍🍳", count: 10)
    #expect(ThermalLabels.customWord(ten + "oops") == ten)
    #expect(ThermalLabels.customWord("a\tb\r\nc") == "a b c")
}
