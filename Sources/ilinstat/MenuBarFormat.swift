import AppKit

struct MenuBarFormat {
    static let padding: CGFloat = 20
    static let states = ThermalLabels.states

    let language: AppLanguage
    let compact: Bool
    var labels: ThermalLabels? = nil

    func title(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState, graphics: MenuBarGraphics? = nil) -> String {
        let word = labels?[thermal] ?? language.thermalLabel(thermal)
        if let graphics { return graphics.thermalIcon ? "" : word }
        return usage(cpu: cpu, ram: ram) + word
    }

    private func usage(cpu: Int?, ram: Int?) -> String {
        let cpuText = Self.percent(cpu, padded: !compact)
        let ramText = Self.percent(ram, padded: !compact)
        let usage = compact ? "\(cpuText)  \(ramText)" : "CPU \(cpuText)  RAM \(ramText)"
        return usage + "  "
    }

    @MainActor func attributedTitle(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState,
                                    graphics: MenuBarGraphics?, fonts: ReadingFonts) -> NSAttributedString {
        guard graphics?.thermalIcon != true else { return NSAttributedString(string: "") }
        let prefix = graphics == nil ? usage(cpu: cpu, ram: ram) : ""
        let result = NSMutableAttributedString(string: prefix, attributes: [.font: fonts.menuLatin])
        result.append(fonts.attributed(labels?[thermal] ?? language.thermalLabel(thermal),
                                       base: ReadingFonts.menuBase, maxHeight: 18))
        return result
    }

    // Proportional figures and figure spaces can make " 88%" wider than "100%".
    // Only measure when changing display settings, never in the sampling loop.
    static func widestPercent(font: NSFont, padded: Bool) -> CGFloat {
        (-1...100).reduce(CGFloat.zero) { widest, value in
            let text = percent(value < 0 ? nil : value, padded: padded) as NSString
            return max(widest, text.size(withAttributes: [.font: font]).width)
        }
    }

    @MainActor func width(font: NSFont, graphics: MenuBarGraphics? = nil, fonts: ReadingFonts? = nil) -> CGFloat {
        if let graphics, graphics.thermalIcon { return graphics.size.width + Self.padding }
        let widths = Self.states.map { state in
            let text = labels?[state] ?? language.thermalLabel(state)
            if let fonts, !fonts.usesSystem {
                return fonts.attributed(text, base: ReadingFonts.menuBase, maxHeight: 18).size().width
            }
            return (text as NSString).size(withAttributes: [.font: font]).width
        }
        let meters: CGFloat
        if let graphics {
            meters = graphics.size.width + 8
        } else {
            let fixed = (compact ? "    " : "CPU   RAM   ") as NSString
            meters = fixed.size(withAttributes: [.font: font]).width + 2 * Self.widestPercent(font: font, padded: !compact)
        }
        return ceil(meters + (widths.max() ?? 0)) + Self.padding
    }

    private static func percent(_ value: Int?, padded: Bool) -> String {
        let digits = value.map(String.init) ?? "–"
        // Figure spaces align the two labeled columns as their values change.
        let padding = padded ? String(repeating: "\u{2007}", count: max(0, 3 - digits.count)) : ""
        return padding + digits + "%"
    }
}
