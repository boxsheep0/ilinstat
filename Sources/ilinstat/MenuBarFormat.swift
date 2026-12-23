import AppKit

struct MenuBarFormat {
    static let padding: CGFloat = 20
    static let itemGap: CGFloat = 8
    static let labelGap: CGFloat = 4
    static let states = ThermalLabels.states

    let language: AppLanguage
    let compact: Bool
    var labels: ThermalLabels? = nil

    func title(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState, graphics: MenuBarGraphics? = nil) -> String {
        let word = labels?[thermal] ?? language.thermalLabel(thermal)
        if let graphics { return graphics.thermalIcon ? "" : word }
        let cpuText = Self.percent(cpu)
        let ramText = Self.percent(ram)
        return compact ? "\(cpuText) \(ramText) \(word)" : "CPU \(cpuText) RAM \(ramText) \(word)"
    }

    // Keep separators independent of the selected typeface, including monospaced fonts.
    @MainActor private static func space(_ width: CGFloat) -> NSAttributedString {
        let font = ReadingFonts.menuBase
        let natural = (" " as NSString).size(withAttributes: [.font: font]).width
        return NSAttributedString(string: " ", attributes: [.font: font, .kern: width - natural])
    }
    @MainActor private static let itemSpace = space(itemGap)
    @MainActor private static let labelSpace = space(labelGap)

    @MainActor func attributedTitle(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState,
                                    graphics: MenuBarGraphics?, fonts: ReadingFonts) -> NSAttributedString {
        guard graphics?.thermalIcon != true else { return NSAttributedString(string: "") }
        let result = NSMutableAttributedString()
        if graphics == nil {
            let attributes: [NSAttributedString.Key: Any] = [.font: fonts.menuLatin]
            for (label, value) in [("CPU", cpu), ("RAM", ram)] {
                if !compact {
                    result.append(NSAttributedString(string: label, attributes: attributes))
                    result.append(Self.labelSpace)
                }
                result.append(NSAttributedString(string: Self.percent(value), attributes: attributes))
                result.append(Self.itemSpace)
            }
        }
        result.append(fonts.attributed(labels?[thermal] ?? language.thermalLabel(thermal),
                                       base: ReadingFonts.menuBase, maxHeight: 18))
        return result
    }

    static func percent(_ value: Int?) -> String { (value.map(String.init) ?? "–") + "%" }

    // Reserve the widest reading only when configuring the status item.
    static func widestPercent(font: NSFont) -> CGFloat {
        (-1...100).reduce(CGFloat.zero) { widest, value in
            let text = percent(value < 0 ? nil : value) as NSString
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
            meters = graphics.width
        } else {
            let labels = compact ? 0 : ["CPU", "RAM"].reduce(CGFloat.zero) {
                $0 + ($1 as NSString).size(withAttributes: [.font: font]).width + Self.labelGap
            }
            meters = labels + 2 * (Self.widestPercent(font: font) + Self.itemGap)
        }
        return ceil(meters + (widths.max() ?? 0)) + Self.padding
    }
}
