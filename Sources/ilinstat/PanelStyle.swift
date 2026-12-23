import AppKit

enum PanelStyle {
    static let width: CGFloat = 392
    static let inset: CGFloat = 12
    static let radius: CGFloat = 30

    /// Keep control glass distinct from the standard fill used to group data.
    @MainActor static func group(in frame: NSRect) -> NSBox {
        let box = NSBox(frame: frame)
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.borderWidth = 0
        box.cornerRadius = radius - inset
        if #available(macOS 14.0, *) {
            box.fillColor = .quaternarySystemFill
        } else {
            box.fillColor = .quaternaryLabelColor
        }
        box.setAccessibilityElement(false)
        return box
    }
}

extension NSButton {
    func usePanelStyle(circular: Bool = false) {
        if #available(macOS 26.0, *) {
            bezelStyle = .glass
            borderShape = circular ? .circle : .capsule
            controlSize = .large
        } else {
            bezelStyle = .rounded
            isBordered = !circular
        }
    }
}
