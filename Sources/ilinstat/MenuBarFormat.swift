import AppKit

struct MenuBarFormat {
    static let padding: CGFloat = 20
    static let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]

    let language: AppLanguage
    let compact: Bool

    func title(cpu: Int?, ram: Int?, thermal: ProcessInfo.ThermalState) -> String {
        let cpuText = percent(cpu)
        let ramText = percent(ram)
        let usage = compact ? "\(cpuText)  \(ramText)" : "CPU \(cpuText)  RAM \(ramText)"
        return "\(usage)  \(language.thermalLabel(thermal))"
    }

    // Reserve the widest reading so adjacent menu items stay in place.
    @MainActor func width(font: NSFont) -> CGFloat {
        let widths = Self.states.map { state in
            let text = title(cpu: 100, ram: 100, thermal: state) as NSString
            return text.size(withAttributes: [.font: font]).width
        }
        return ceil(widths.max() ?? 0) + Self.padding
    }

    private func percent(_ value: Int?) -> String {
        let digits = value.map(String.init) ?? "–"
        // Figure spaces align the two labeled columns as their values change.
        let padding = compact ? "" : String(repeating: "\u{2007}", count: max(0, 3 - digits.count))
        return padding + digits + "%"
    }
}
