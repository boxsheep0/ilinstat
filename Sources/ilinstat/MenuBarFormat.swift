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
        let cpuText = percent(cpu)
        let ramText = percent(ram)
        let usage = compact ? "\(cpuText)  \(ramText)" : "CPU \(cpuText)  RAM \(ramText)"
        return "\(usage)  \(word)"
    }

    // Reserve the widest reading so adjacent menu items stay in place.
    @MainActor func width(font: NSFont, graphics: MenuBarGraphics? = nil) -> CGFloat {
        let widths = Self.states.map { state in
            let text = title(cpu: 100, ram: 100, thermal: state, graphics: graphics) as NSString
            return text.size(withAttributes: [.font: font]).width
        }
        let meters = graphics.map { $0.size.width + ($0.thermalIcon ? 0 : 8) } ?? 0
        return meters + ceil(widths.max() ?? 0) + Self.padding
    }

    private func percent(_ value: Int?) -> String {
        let digits = value.map(String.init) ?? "–"
        // Figure spaces align the two labeled columns as their values change.
        let padding = compact ? "" : String(repeating: "\u{2007}", count: max(0, 3 - digits.count))
        return padding + digits + "%"
    }
}
