import AppKit

/// A fixed glyph box, independent of the amount of ink inside it.
struct UsageMeter {
    let style: UsageStyle
    private let lettering: InkMeter?

    init(_ style: UsageStyle, label: String, font: NSFont) {
        self.style = style
        lettering = style == .ink ? InkMeter(label: label, font: font) : nil
    }

    var width: CGFloat {
        switch style {
        case .percentage: 0 // Measured from the live string by MenuBarGraphics.
        case .ring, .moonPhase, .overtime: 16
        case .verticalBar: 8
        case .horizontalBar: 28
        case .catEyes: 22
        case .ink: lettering?.width ?? 0
        case .petriDish: 18
        case .appleBite: 17
        case .officeWorker: 24
        }
    }

    /// Darker accents on bright backgrounds, lighter ones on dark backgrounds.
    private func highlight(dark: Bool) -> CGColor {
        let rgb: Int = switch style {
        case .overtime: dark ? 0xffdb62 : 0xcc7900
        case .petriDish, .appleBite: dark ? 0x71ed93 : 0x008545
        case .ink, .moonPhase: dark ? 0xd4bbff : 0x663bb5
        default: dark ? 0x6adcff : 0x006ab2
        }
        return CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                       blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    func draw(_ value: Int?, in frame: CGRect, context c: CGContext, left: Bool = true,
              sweat: Bool = false, reacting: Bool = false, accents: Bool = false, dark: Bool = false) {
        c.saveGState()
        defer { c.restoreGState() }
        let ink = CGColor(gray: dark ? 1 : 0, alpha: 1)
        let accent = accents ? highlight(dark: dark) : nil
        guard let value else {
            c.setFillColor(ink)
            c.fill(CGRect(x: frame.minX, y: frame.midY - 1, width: frame.width, height: 2))
            return
        }
        let level = min(100, max(0, value))
        let fraction = CGFloat(level) / 100
        switch style {
        case .catEyes, .moonPhase, .appleBite:
            ShapeMeters.draw(style, value: level, in: frame, context: c, left: left, sweat: sweat,
                             blinking: reacting, accent: accent, ink: ink)
        case .overtime, .petriDish, .officeWorker:
            PixelMeters.draw(style, value: level, in: frame, context: c, reacting: reacting, accent: accent, ink: ink)
        case .ink:
            lettering?.draw(value: level, in: frame, context: c, ink: accent ?? ink)
        case .ring:
            let thickness: CGFloat = 2.5
            c.setLineWidth(thickness)
            c.setStrokeColor(gray: dark ? 1 : 0, alpha: 0.28)
            c.strokeEllipse(in: frame.insetBy(dx: thickness / 2, dy: thickness / 2))
            guard fraction > 0 else { return }
            c.setStrokeColor(accent ?? ink)
            c.addArc(center: CGPoint(x: frame.midX, y: frame.midY),
                     radius: (frame.width - thickness) / 2, startAngle: .pi / 2,
                     endAngle: .pi / 2 - 2 * .pi * fraction, clockwise: true)
            c.strokePath()
        case .verticalBar, .horizontalBar:
            let vertical = style == .verticalBar
            let track = vertical ? frame : frame.insetBy(dx: 0, dy: 4)
            c.addPath(CGPath(roundedRect: track, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            c.clip()
            c.setFillColor(gray: dark ? 1 : 0, alpha: 0.28)
            c.fill(track)
            var fill = track
            if vertical { fill.size.height *= fraction } else { fill.size.width *= fraction }
            c.setFillColor(accent ?? ink)
            c.fill(fill)
        case .percentage:
            break
        }
    }

    // Static menu samples help people find a style without changing their live meters.
    func preview() -> NSImage {
        let image = NSImage(size: NSSize(width: 30, height: 18), flipped: false) { bounds in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            if style == .percentage {
                let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
                let text = "%" as NSString
                let w = text.size(withAttributes: [.font: font]).width
                text.draw(at: CGPoint(x: floor((30 - w) / 2), y: 1),
                          withAttributes: [.font: font, .foregroundColor: NSColor.black])
            } else {
                let scale = min(1, bounds.width / width)
                c.translateBy(x: floor((bounds.width - width * scale) / 2), y: (bounds.height - 16 * scale) / 2)
                c.scaleBy(x: scale, y: scale)
                draw(57, in: CGRect(x: 0, y: 0, width: width, height: 16), context: c)
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
