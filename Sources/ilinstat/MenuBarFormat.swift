import AppKit

struct MenuBarFormat {
    static let sideInset: CGFloat = 6
    static let itemGap: CGFloat = 8
    static let labelGap: CGFloat = 4
    static let states = ThermalLabels.states

    let language: AppLanguage
    let compact: Bool
    var labels: ThermalLabels? = nil
    var showCPU = true
    var showRAM = true
    var showThermal = true

    func title(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState, graphics: MenuBarGraphics? = nil) -> String {
        let word = labels?[thermal] ?? language.thermalLabel(thermal)
        if let graphics { return graphics.hasTitle ? word : "" }
        var items: [String] = []
        if showCPU { items.append((compact ? "" : "CPU ") + Self.percent(cpu)) }
        if showRAM { items.append((compact ? "" : "RAM ") + Self.percent(ram)) }
        if showThermal { items.append(word) }
        return items.joined(separator: " ")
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
        guard graphics?.hasTitle != false else { return NSAttributedString(string: "") }
        let result = NSMutableAttributedString()
        if graphics == nil {
            let attributes: [NSAttributedString.Key: Any] = [.font: fonts.menuLatin]
            for (label, value, visible) in [("CPU", cpu, showCPU), ("RAM", ram, showRAM)] where visible {
                if result.length != 0 { result.append(Self.itemSpace) }
                if !compact {
                    result.append(NSAttributedString(string: label, attributes: attributes))
                    result.append(Self.labelSpace)
                }
                result.append(NSAttributedString(string: Self.percent(value), attributes: attributes))
            }
        }
        if showThermal {
            if result.length != 0 { result.append(Self.itemSpace) }
            result.append(fonts.attributed(labels?[thermal] ?? language.thermalLabel(thermal),
                                           base: ReadingFonts.menuBase, maxHeight: 18))
        }
        return result
    }

    static func percent(_ value: Int?) -> String { (value.map(String.init) ?? "–") + "%" }

    // Size only the runs on screen. The template already includes the part of
    // the 8 pt gap that AppKit doesn't supply between an image and its title.
    @MainActor static func width(image: NSImage?, title: NSAttributedString, nativeGap: CGFloat = 0) -> CGFloat {
        let gap = image != nil && title.length > 0 ? nativeGap : 0
        return ceil((image?.size.width ?? 0) + gap + title.size().width) + 2 * sideInset
    }
}
