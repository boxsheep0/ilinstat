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
@Test func menuBarWidthTracksTheCurrentTitleAndNumbers() {
    let fonts = ReadingFonts()
    for language in [AppLanguage.english, .traditional, .simplified] {
        for compact in [false, true] {
            let format = MenuBarFormat(language: language, compact: compact)
            func measure(_ percent: Int, _ state: ProcessInfo.ThermalState) -> CGFloat {
                let title = format.attributedTitle(cpu: percent, ram: percent, thermal: state,
                                                   graphics: nil, fonts: fonts)
                let width = MenuBarFormat.width(image: nil, title: title)
                #expect(width - ceil(title.size().width) == 12)
                return width
            }
            for state in ThermalLabels.states {
                let short = measure(1, state)
                #expect(measure(100, state) > short)
                #expect(measure(1, state) == short)
            }
        }
    }
}

@MainActor
@Test func catModeDoesNotReserveSpaceForAnInactiveLabel() throws {
    let fonts = ReadingFonts()
    var prefs = Preferences()
    prefs.cpuStyle = .ring
    prefs.ramStyle = .ring
    prefs.compactMenuBar = true
    let meters = try #require(MenuBarGraphics(preferences: prefs, font: fonts.menuLatin))
    let format = MenuBarFormat(language: .english, compact: true, labels: ThermalPersonality.cat.labels(in: .english))
    func measure(_ state: ProcessInfo.ThermalState) -> CGFloat {
        let title = format.attributedTitle(cpu: 3, ram: 44, thermal: state, graphics: meters, fonts: fonts)
        let image = meters.image(cpu: 3, ram: 44, thermal: state)
        let width = MenuBarFormat.width(image: image, title: title, nativeGap: meters.nativeGap)
        // Two 16 pt rings, two 8 pt gaps, then the current word with 6 pt per side.
        #expect(width == 60 + ceil(title.size().width))
        return width
    }
    let nominal = measure(.nominal)
    #expect(measure(.critical) > nominal)
    #expect(measure(.nominal) == nominal)
}

@MainActor
@Test func menuBarDisplayCombinations() throws {
    _ = NSApplication.shared
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    var prefs = Preferences()
    for cpu in UsageStyle.allCases {
        for ram in UsageStyle.allCases {
            for icons in [false, true] {
                prefs.cpuStyle = cpu
                prefs.ramStyle = ram
                prefs.thermalIcon = icons
                prefs.compactMenuBar = false
                let labeled = MenuBarGraphics(preferences: prefs, font: font)
                if cpu == .percentage && ram == .percentage && !icons {
                    #expect(labeled == nil)
                    continue
                }
                prefs.compactMenuBar = true
                let compact = try #require(MenuBarGraphics(preferences: prefs, font: font))
                let full = try #require(labeled)
                let first = compact.image(cpu: nil, ram: 1, thermal: .fair)
                let last = compact.image(cpu: 100, ram: 100, thermal: .critical)
                #expect(first.isTemplate && last.isTemplate)
                #expect(first.size.height == 18 && last.size.height == 18)
                let labeledImage = full.image(cpu: 100, ram: 100, thermal: .critical)
                if cpu == .ink && ram == .ink {
                    #expect(last.size == labeledImage.size)
                } else {
                    #expect(last.size.width < labeledImage.size.width)
                }
                let small = compact.image(cpu: 1, ram: 1, thermal: .nominal)
                if cpu == .percentage || ram == .percentage {
                    #expect(small.size.width < last.size.width)
                } else {
                    #expect(small.size == last.size)
                }
                if icons {
                    let width = MenuBarFormat.width(image: small, title: NSAttributedString(string: ""))
                    #expect(width == small.size.width + 12)
                }
            }
        }
    }
}

/// Render at 2x. Sample alpha in points measured from the bottom left, just
/// like the status image's drawing context. Color is supplied by macOS.
@MainActor
private func renderMeter(_ style: UsageStyle, value: Int?, thermal: ProcessInfo.ThermalState = .nominal)
    throws -> NSBitmapImageRep {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.cpuStyle = style
    prefs.ramStyle = .horizontalBar
    prefs.thermalIcon = true
    prefs.compactMenuBar = true
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let graphics = try #require(MenuBarGraphics(preferences: prefs, font: font))
    let image = graphics.image(cpu: value, ram: 75, thermal: thermal)
    return try renderImage(image)
}

@MainActor
private func renderImage(_ image: NSImage) throws -> NSBitmapImageRep {
    let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 2),
        pixelsHigh: Int(image.size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    bitmap.size = image.size
    let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.cgContext.clear(NSRect(origin: .zero, size: image.size))
    image.draw(in: NSRect(origin: .zero, size: image.size))
    return bitmap
}

@MainActor
@Test func ringGapsIncludeTheNativeThermalTitle() throws {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.compactMenuBar = true
    prefs.cpuStyle = .ring
    prefs.ramStyle = .ring
    var meters = try #require(MenuBarGraphics(preferences: prefs, font: ReadingFonts.menuBase))
    let format = MenuBarFormat(language: .english, compact: true, labels: ThermalPersonality.cat.labels(in: .english))
    #expect(format.title(cpu: 3, ram: 44, thermal: .nominal, graphics: meters) == "Meow")
    for nativeGap: CGFloat in [2, 0, 4] {
        meters.nativeGap = nativeGap
        let bitmap = try renderImage(meters.image(cpu: 3, ram: 44, thermal: .nominal))
        let painted = (0..<Int(bitmap.size.width)).filter { bitmap.alpha($0, 9) > 0 }
        let firstEnd = try #require(painted.last { $0 < 20 })
        let secondStart = try #require(painted.first { $0 >= 20 })
        let secondEnd = try #require(painted.last)
        #expect(secondStart - firstEnd - 1 == 8)
        #expect(bitmap.size.width + nativeGap - CGFloat(secondEnd + 1) == 8)
        #expect(painted.first == 0)
    }
}

@MainActor
@Test func mixedPercentageHasNoUnusedWidthAtEitherEdge() throws {
    _ = NSApplication.shared
    var prefs = Preferences()
    prefs.compactMenuBar = true
    prefs.cpuStyle = .horizontalBar
    prefs.ramStyle = .percentage
    let font = ReadingFonts.menuBase
    let meters = try #require(MenuBarGraphics(preferences: prefs, font: font))
    for value in [nil, 1, 44, 100] {
        let bitmap = try renderImage(meters.image(cpu: 100, ram: value, thermal: .nominal))
        let number = MenuBarFormat.percent(value) as NSString
        let numberStart = Int(bitmap.size.width + meters.nativeGap - 8 - ceil(number.size(withAttributes: [.font: font]).width))
        #expect(numberStart == 28 + 8)
        #expect(bitmap.alpha(0, 9) > 0.5)
        #expect(bitmap.alpha(numberStart - 9, 9) > 0.5)
        #expect((numberStart - 8..<numberStart).allSatisfy { bitmap.alpha($0, 9) == 0 })
    }
}

@MainActor
@Test func textSeparatorsHaveFixedAdvancesAcrossFonts() {
    _ = NSApplication.shared
    for family in [nil, "Avenir Next", "Courier New", "Comic Sans MS"] {
        let fonts = ReadingFonts(.init(latin: family))
        for compact in [false, true] {
            let format = MenuBarFormat(language: .english, compact: compact)
            let title = format.attributedTitle(cpu: 7, ram: 100, thermal: .fair, graphics: nil, fonts: fonts)
            let line = CTLineCreateWithAttributedString(title)
            // Caret offsets split kerning between neighbors. Inspect the advance
            // of each separator glyph, which is what the menu bar draws.
            let runs = CTLineGetGlyphRuns(line) as! [CTRun]
            let gaps = runs.compactMap { run -> CGFloat? in
                let range = CTRunGetStringRange(run)
                guard range.length == 1, (title.string as NSString).character(at: range.location) == 32 else { return nil }
                return CTRunGetTypographicBounds(run, CFRange(location: 0, length: 1), nil, nil, nil)
            }
            let expected: [CGFloat] = compact ? [8, 8] : [4, 8, 4, 8]
            #expect(gaps.count == expected.count)
            for (actual, target) in zip(gaps, expected) {
                #expect(abs(actual - target) < 0.1, "\(family ?? "System") \(gaps)")
            }
        }
    }
}

private extension NSBitmapImageRep {
    func alpha(_ x: Int, _ y: Int) -> CGFloat {
        colorAt(x: 2 * x, y: pixelsHigh - 1 - 2 * y)?.alphaComponent ?? 0
    }
}

@MainActor
@Test func meterFillDirectionAndMissingReadings() throws {
    let ring = try renderMeter(.ring, value: 25)
    #expect(ring.alpha(13, 13) > 0.9)
    #expect(ring.alpha(3, 13) < 0.5)
    #expect(ring.alpha(8, 9) == 0)
    let vertical = try renderMeter(.verticalBar, value: 50)
    #expect(vertical.alpha(4, 4) > 0.9)
    #expect(vertical.alpha(4, 14) < 0.5)
    let horizontal = try renderMeter(.horizontalBar, value: 25)
    #expect(horizontal.alpha(3, 9) > 0.9)
    #expect(horizontal.alpha(11, 9) < 0.5)
    // RAM has its own 75% reading, independent of the CPU.
    #expect(horizontal.alpha(36 + 17, 9) > 0.9)
    #expect(horizontal.alpha(36 + 25, 9) < 0.5)
    for (style, x, y) in [(UsageStyle.ring, 1, 9), (.verticalBar, 4, 5), (.horizontalBar, 4, 9)] {
        let missing = try renderMeter(style, value: nil)
        let idle = try renderMeter(style, value: 0)
        let full = try renderMeter(style, value: 100)
        #expect(missing.alpha(3, 9) > 0.9 && missing.alpha(3, 6) == 0)
        #expect(missing.pixelsWide == 2 * (6 + 8 + 28 + 8 + 19))
        #expect((0.15...0.4).contains(idle.alpha(x, y)))
        #expect(full.alpha(x, y) > 0.9)
    }
}

@MainActor
@Test func fourDistinctThermalIcons() throws {
    var icons = Set<[Bool]>()
    for state in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
        let bitmap = try renderMeter(.ring, value: 50, thermal: state)
        let start = Int(bitmap.size.width) - 19
        let pixels = (start..<(start + 19)).flatMap { x in
            (0..<18).map { y in bitmap.alpha(x, y) > 0.5 }
        }
        #expect(pixels.filter { $0 }.count > 20)
        icons.insert(pixels)
    }
    #expect(icons.count == 4)
}

@MainActor
@Test func colorAndReactionFramesKeepTypographyAndGap() throws {
    _ = NSApplication.shared
    let font = ReadingFonts(.init(latin: "Futura")).menuLatin
    let styles: [UsageStyle] = [.catEyes, .overtime, .ink, .moonPhase, .petriDish, .appleBite, .officeWorker]
    var prefs = Preferences()
    prefs.compactMenuBar = true
    for style in styles {
        prefs.cpuStyle = style
        prefs.ramStyle = .catEyes
        let cpuWidth = Int(UsageMeter(style, label: "CPU", font: font).width)
        for icons in [true, false] {
            prefs.thermalIcon = icons
            prefs.meterAccents = false
            let mono = try #require(MenuBarGraphics(preferences: prefs, font: font))
            let reference = mono.image(cpu: 0, ram: 100, thermal: .nominal)
            #expect(reference.isTemplate)
            prefs.meterAccents = true
            let color = try #require(MenuBarGraphics(preferences: prefs, font: font))
            for dark in [false, true] {
                let still = color.image(cpu: 57, ram: 66, thermal: .critical, dark: dark)
                let moving = color.image(cpu: 97, ram: 5, thermal: .critical, reaction: [.cpu, .ram], dark: dark)
                #expect(!still.isTemplate && !moving.isTemplate)
                #expect(still.size == reference.size && moving.size == reference.size)
                let bitmap = try renderImage(still)
                let colors = (0..<(cpuWidth * 2)).flatMap { x in
                    (0..<bitmap.pixelsHigh).compactMap { y in bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) }
                }
                #expect(colors.contains { $0.alphaComponent > 0.3 && $0.saturationComponent > 0.15 }, "\(style)")
                for start in [cpuWidth, cpuWidth + 8 + 22] {
                    let end = min(start + 8, bitmap.pixelsWide / 2)
                    let clear = (start*2..<end*2).allSatisfy { x in
                        (0..<bitmap.pixelsHigh).allSatisfy { y in bitmap.colorAt(x: x, y: y)?.alphaComponent == 0 }
                    }
                    #expect(clear, "\(style) gap at \(start)")
                }
                if icons {
                    let glyphInk = (bitmap.pixelsWide-38..<bitmap.pixelsWide).flatMap { x in
                        (0..<bitmap.pixelsHigh).compactMap { y in bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) }
                    }.filter { $0.alphaComponent > 0.8 }
                    #expect(glyphInk.count > 20)
                    #expect(glyphInk.allSatisfy { ($0.redComponent > 0.5) == dark })
                }
            }
        }
    }
}

@MainActor
@Test func settingsMetersAndSwitchesFitAllLanguages() throws {
    _ = NSApplication.shared
    for language in [AppLanguage.english, .traditional, .simplified] {
        var prefs = Preferences()
        prefs.language = language
        prefs.cpuStyle = .officeWorker
        prefs.ramStyle = .moonPhase
        let view = SettingsView(preferences: prefs) { _ in }
        let menus = view.subviews.compactMap { $0 as? NSPopUpButton }.filter {
            ["cpuStyle","ramStyle"].contains($0.identifier?.rawValue ?? "")
        }
        #expect(menus.count == 2)
        for menu in menus {
            #expect(menu.itemArray.count == 11)
            #expect(menu.intrinsicContentSize.width <= menu.frame.width, "\(language) \(menu.intrinsicContentSize)")
            #expect(menu.itemArray.allSatisfy { $0.image?.isTemplate == true })
        }
        for label in view.subviews.compactMap({ $0 as? NSTextField }) where
            [language.compactMenuBar, language.meterAccents].contains(label.stringValue) {
            #expect(label.intrinsicContentSize.width <= label.frame.width)
        }
    }
}
